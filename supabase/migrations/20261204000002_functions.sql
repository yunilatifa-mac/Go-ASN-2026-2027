-- =====================================================================
-- GO ASN 2026 – Migrasi 2: fungsi peran, ujian, dan penilaian (backend)
-- Seluruh penilaian dihitung di database (security definer).
-- Browser tidak pernah menerima bobot/kunci jawaban sebelum ujian selesai.
-- =====================================================================

-- ---------- Normalisasi nama ----------
create or replace function public.normalize_name(p text) returns text
language sql immutable as $$ select lower(regexp_replace(trim(coalesce(p, '')), '\s+', ' ', 'g')) $$;

-- ---------- Peran pengguna aktif ----------
-- Peserta dianggap tidak aktif bila kode aksesnya nonaktif atau kedaluwarsa.
create or replace function public.current_app_role() returns public.app_role
language sql stable security definer set search_path = public as $$
  select case
           when r.role = 'peserta' and not exists (
             select 1 from public.students s
             join public.access_codes c on c.student_id = s.id
             where s.user_id = r.user_id
               and c.is_active
               and (c.expires_at is null or c.expires_at > now())
           ) then null
           else r.role
         end
  from public.user_roles r
  where r.user_id = auth.uid()
$$;

create or replace function public.is_super_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.current_app_role() = 'super_admin', false)
$$;

create or replace function public.current_teacher_id() returns uuid
language sql stable security definer set search_path = public as $$
  select t.id from public.teachers t
  where t.user_id = auth.uid() and public.current_app_role() = 'guru'
$$;

create or replace function public.current_student_id() returns uuid
language sql stable security definer set search_path = public as $$
  select s.id from public.students s
  where s.user_id = auth.uid() and public.current_app_role() = 'peserta'
$$;

create or replace function public.teacher_has_student(p_student_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.students s
    where s.id = p_student_id
      and s.teacher_id is not null
      and s.teacher_id = public.current_teacher_id()
  )
$$;

-- Informasi akun yang sedang masuk (dipakai frontend setelah login)
create or replace function public.get_my_account() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'user_id', auth.uid(),
    'role', public.current_app_role(),
    'raw_role', (select role from public.user_roles where user_id = auth.uid()),
    'full_name', (select full_name from public.profiles where id = auth.uid()),
    'teacher_id', (select id from public.teachers where user_id = auth.uid()),
    'student', (
      select jsonb_build_object(
        'id', s.id, 'participant_number', s.participant_number, 'study_group', s.study_group,
        'is_netra', s.is_netra, 'is_kdkmp_knmp', s.is_kdkmp_knmp, 'tpk_score', s.tpk_score,
        'teacher_name', (select p.full_name from public.teachers t join public.profiles p on p.id = t.user_id where t.id = s.teacher_id)
      )
      from public.students s where s.user_id = auth.uid()
    )
  )
$$;

-- ---------- Login peserta: nama lengkap + kode akses ----------
-- Mengembalikan email teknis akun peserta bila nama & kode cocok dan kode aktif.
-- Frontend lalu masuk dengan email tersebut dan kode akses sebagai kata sandi.
create or replace function public.participant_login_email(p_full_name text, p_code text) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_email text;
  v_code_id uuid;
begin
  select u.email, c.id into v_email, v_code_id
  from public.access_codes c
  join public.students s on s.id = c.student_id
  join public.profiles p on p.id = s.user_id
  join auth.users u on u.id = s.user_id
  where c.code = upper(trim(p_code))
    and public.normalize_name(p.full_name) = public.normalize_name(p_full_name)
    and c.is_active
    and (c.expires_at is null or c.expires_at > now());

  if v_code_id is not null then
    update public.access_codes set last_used_at = now() where id = v_code_id;
  end if;
  return v_email;  -- null bila tidak cocok (pesan galat dibuat generik di frontend)
end $$;

-- ---------- Ambang batas SKD ----------
create or replace function public.evaluate_passing(
  p_need public.need_type, p_twk int, p_tiu int, p_tkp int
) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  g public.passing_grade_settings;
  v_total int := coalesce(p_twk, 0) + coalesce(p_tiu, 0) + coalesce(p_tkp, 0);
  v_items jsonb;
  v_ok boolean;
begin
  select * into g from public.passing_grade_settings where need_type = p_need;
  if g.need_type is null then
    return jsonb_build_object('passed', null, 'items', '[]'::jsonb, 'note', 'Ambang batas belum diatur');
  end if;

  if g.rule = 'per_subtest' then
    v_items := jsonb_build_array(
      jsonb_build_object('key', 'TWK', 'label', 'TWK', 'required', g.twk_min, 'value', p_twk, 'ok', p_twk >= g.twk_min),
      jsonb_build_object('key', 'TIU', 'label', 'TIU', 'required', g.tiu_min, 'value', p_tiu, 'ok', p_tiu >= g.tiu_min),
      jsonb_build_object('key', 'TKP', 'label', 'TKP', 'required', g.tkp_min, 'value', p_tkp, 'ok', p_tkp >= g.tkp_min)
    );
    v_ok := p_twk >= g.twk_min and p_tiu >= g.tiu_min and p_tkp >= g.tkp_min;
  elsif g.rule = 'total_and_tiu' then
    v_items := jsonb_build_array(
      jsonb_build_object('key', 'TOTAL', 'label', 'Nilai kumulatif SKD', 'required', g.total_min, 'value', v_total, 'ok', v_total >= g.total_min),
      jsonb_build_object('key', 'TIU', 'label', 'TIU', 'required', g.tiu_min, 'value', p_tiu, 'ok', p_tiu >= g.tiu_min)
    );
    v_ok := v_total >= g.total_min and p_tiu >= g.tiu_min;
  else
    v_items := '[]'::jsonb;
    v_ok := null;  -- olahragawan berprestasi: nilai terendah pelamar, tidak dapat ditentukan dalam simulasi
  end if;

  return jsonb_build_object(
    'need_type', g.need_type, 'label', g.label, 'rule', g.rule,
    'passed', v_ok, 'items', v_items, 'total', v_total,
    'note', g.description, 'regulation_ref', g.regulation_ref
  );
end $$;

-- ---------- Validasi paket terhadap ketentuan resmi ----------
create or replace function public._package_problems(p_package_id uuid) returns text[]
language plpgsql stable security definer set search_path = public as $$
declare
  pkg public.exam_packages;
  v_problems text[] := '{}';
  r record;
  v_count int;
begin
  select * into pkg from public.exam_packages where id = p_package_id;
  if pkg.id is null then return array['Paket tidak ditemukan']; end if;

  select count(*) into v_count from public.package_questions where package_id = pkg.id;
  if v_count = 0 then v_problems := array_append(v_problems, 'Paket belum berisi soal'); end if;

  -- jenis soal harus sesuai jenis ujian
  if exists (
    select 1 from public.package_questions pq join public.questions q on q.id = pq.question_id
    where pq.package_id = pkg.id
      and ((pkg.exam_kind = 'SKD' and q.subtest = 'SKB') or (pkg.exam_kind = 'SKB' and q.subtest <> 'SKB'))
  ) then
    v_problems := v_problems || format('Paket %s hanya boleh berisi soal %s', pkg.exam_kind,
      case when pkg.exam_kind = 'SKD' then 'TWK/TIU/TKP' else 'SKB' end);
  end if;

  -- jumlah soal simulasi wajib sesuai ketentuan
  if pkg.mode = 'simulasi' and pkg.exam_kind = 'SKD' then
    for r in
      select ss.subtest, ss.question_count,
             (select count(*) from public.package_questions pq join public.questions q on q.id = pq.question_id
              where pq.package_id = pkg.id and q.subtest = ss.subtest) as n
      from public.score_settings ss where ss.subtest in ('TWK', 'TIU', 'TKP')
    loop
      if r.n <> r.question_count then
        v_problems := v_problems || format('%s harus %s soal (saat ini %s)', r.subtest, r.question_count, r.n);
      end if;
    end loop;
  elsif pkg.mode = 'simulasi' and pkg.exam_kind = 'SKB' then
    if v_count <> coalesce(pkg.skb_question_count, -1) then
      v_problems := v_problems || format('SKB harus %s soal (saat ini %s)', pkg.skb_question_count, v_count);
    end if;
  end if;

  -- kelengkapan pilihan jawaban
  for r in
    select q.code, q.subtest,
           count(o.id) as n_opt,
           count(o.id) filter (where o.weight > 0) as n_pos,
           min(o.weight) as minw, max(o.weight) as maxw,
           count(o.id) filter (where o.weight = (select max(o2.weight) from public.answer_options o2 where o2.question_id = q.id)) as n_top
    from public.package_questions pq
    join public.questions q on q.id = pq.question_id
    left join public.answer_options o on o.question_id = q.id
    where pq.package_id = pkg.id
    group by q.id, q.code, q.subtest
  loop
    if r.subtest = 'TKP' then
      if r.n_opt <> 5 or r.minw < 1 or r.maxw > 5 then
        v_problems := v_problems || format('Soal %s: TKP wajib 5 pilihan dengan bobot 1–5', r.code);
      end if;
    else
      if r.n_opt < 2 or r.n_pos <> 1 or r.n_top <> 1 then
        v_problems := v_problems || format('Soal %s: wajib memiliki tepat satu kunci jawaban', r.code);
      end if;
    end if;
  end loop;

  return v_problems;
end $$;

create or replace function public.validate_package(p_package_id uuid) returns text[]
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_super_admin() then raise exception 'Akses ditolak' using errcode = '42501'; end if;
  return public._package_problems(p_package_id);
end $$;

create or replace function public._guard_publish() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_problems text[];
begin
  if new.is_published and (tg_op = 'INSERT' or not old.is_published) then
    v_problems := public._package_problems(new.id);
    if array_length(v_problems, 1) > 0 then
      raise exception 'Paket belum dapat diterbitkan: %', array_to_string(v_problems, '; ');
    end if;
  end if;
  return new;
end $$;

create trigger exam_packages_guard_publish
  before update of is_published on public.exam_packages
  for each row execute function public._guard_publish();

-- ---------- Finalisasi & penilaian sesi (internal) ----------
create or replace function public._finalize_session(p_session_id uuid, p_reason text) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  s public.exam_sessions;
  pkg public.exam_packages;
  st public.students;
  rules public.exam_rules;
  v_twk int; v_tiu int; v_tkp int; v_skb int;
  v_bonus int := 0;
  v_max int; v_answered int; v_qcount int;
  v_total int;
  v_comp jsonb;
  v_pass jsonb := '{}'::jsonb;
  v_passed boolean;
  v_result uuid;
  v_has_twk boolean; v_has_tiu boolean; v_has_tkp boolean;
  lb public.leaderboard;
begin
  select * into s from public.exam_sessions where id = p_session_id for update;
  if s.id is null then raise exception 'Sesi tidak ditemukan'; end if;
  if s.status = 'selesai' then
    select id into v_result from public.exam_results where session_id = s.id;
    return v_result;
  end if;

  select * into pkg from public.exam_packages where id = s.package_id;
  select * into st from public.students where id = s.student_id;
  select * into rules from public.exam_rules where exam_kind = pkg.exam_kind;

  with q as (
    select qid from unnest(s.question_order) as qid
  ), opt as (
    select o.question_id, max(o.weight) as maxw
    from public.answer_options o where o.question_id in (select qid from q)
    group by o.question_id
  ), sc as (
    select qs.id, qs.subtest, qs.materi, a.option_id,
           case
             when a.option_id is null then ss.blank_weight
             when qs.subtest = 'TKP' then greatest(ss.min_option_weight, least(ss.max_option_weight, ao.weight))
             when ao.weight > 0 and ao.weight = opt.maxw then ss.correct_weight
             else ss.wrong_weight
           end as pts,
           case when qs.subtest = 'TKP' then ss.max_option_weight else ss.correct_weight end as maxpts,
           (a.option_id is not null and qs.subtest <> 'TKP' and ao.weight > 0 and ao.weight = opt.maxw) as is_correct
    from q
    join public.questions qs on qs.id = q.qid
    join public.score_settings ss on ss.subtest = qs.subtest
    left join opt on opt.question_id = qs.id
    left join public.student_answers a on a.session_id = s.id and a.question_id = qs.id
    left join public.answer_options ao on ao.id = a.option_id
  )
  select
    coalesce(sum(pts) filter (where subtest = 'TWK'), 0),
    coalesce(sum(pts) filter (where subtest = 'TIU'), 0),
    coalesce(sum(pts) filter (where subtest = 'TKP'), 0),
    coalesce(sum(pts) filter (where subtest = 'SKB'), 0),
    coalesce(sum(maxpts), 0),
    count(option_id),
    count(*),
    bool_or(subtest = 'TWK'), bool_or(subtest = 'TIU'), bool_or(subtest = 'TKP'),
    (select coalesce(jsonb_agg(c order by c ->> 'subtest', c ->> 'materi'), '[]'::jsonb)
       from (select jsonb_build_object(
                      'subtest', subtest, 'materi', materi,
                      'score', sum(pts), 'max', sum(maxpts),
                      'questions', count(*), 'answered', count(option_id),
                      'correct', count(*) filter (where is_correct)) as c
             from sc group by subtest, materi) x)
  into v_twk, v_tiu, v_tkp, v_skb, v_max, v_answered, v_qcount, v_has_twk, v_has_tiu, v_has_tkp, v_comp
  from sc;

  if pkg.exam_kind = 'SKB' then
    if pkg.apply_tpk_bonus and st.is_kdkmp_knmp and st.tpk_score is not null
       and st.tpk_score >= coalesce(rules.tpk_min_score, 120) then
      v_bonus := round(v_max * coalesce(rules.tpk_bonus_percent, 10) / 100.0);
    end if;
    v_total := least(v_skb + v_bonus, v_max);   -- nilai akhir tidak melebihi nilai maksimal SKB
    v_pass := jsonb_build_object('passed', null,
      'note', 'Simulasi SKB tidak memiliki ambang batas dalam KepmenPANRB 674/2026.',
      'tpk_bonus', jsonb_build_object('applied', v_bonus > 0, 'bonus', v_bonus,
                                      'tpk_score', st.tpk_score, 'tpk_min', rules.tpk_min_score));
    v_passed := null;
  else
    v_total := v_twk + v_tiu + v_tkp;
    if pkg.mode = 'simulasi' then
      v_pass := public.evaluate_passing(s.need_type, v_twk, v_tiu, v_tkp);
      v_passed := (v_pass ->> 'passed')::boolean;
    else
      v_pass := jsonb_build_object('passed', null,
        'note', 'Latihan per materi tidak dinilai terhadap ambang batas SKD.');
      v_passed := null;
    end if;
  end if;

  insert into public.exam_results (
    session_id, student_id, package_id, exam_kind, mode, need_type,
    score_twk, score_tiu, score_tkp, score_skb_raw, score_skb_bonus,
    total_score, max_score, question_count, answered_count, blank_count,
    passed, pass_detail, competency, finished_at
  ) values (
    s.id, s.student_id, s.package_id, pkg.exam_kind, pkg.mode, s.need_type,
    case when pkg.exam_kind = 'SKD' and v_has_twk then v_twk end,
    case when pkg.exam_kind = 'SKD' and v_has_tiu then v_tiu end,
    case when pkg.exam_kind = 'SKD' and v_has_tkp then v_tkp end,
    case when pkg.exam_kind = 'SKB' then v_skb end,
    case when pkg.exam_kind = 'SKB' then v_bonus end,
    v_total, v_max, v_qcount, v_answered, v_qcount - v_answered,
    v_passed, v_pass, v_comp, least(now(), s.deadline_at + interval '1 minute')
  ) returning id into v_result;

  update public.exam_sessions
     set status = 'selesai',
         finished_at = least(now(), s.deadline_at + interval '1 minute'),
         finish_reason = p_reason
   where id = s.id;

  -- leaderboard: hanya simulasi SKD lengkap, simpan nilai tertinggi
  if pkg.exam_kind = 'SKD' and pkg.mode = 'simulasi' then
    select * into lb from public.leaderboard where student_id = s.student_id and package_id = s.package_id for update;
    if lb.student_id is null then
      insert into public.leaderboard (student_id, package_id, best_result_id, best_total, best_twk, best_tiu, best_tkp, attempts, achieved_at)
      values (s.student_id, s.package_id, v_result, v_total, v_twk, v_tiu, v_tkp, 1, now());
    else
      update public.leaderboard set
        attempts = lb.attempts + 1,
        updated_at = now(),
        best_result_id = case when (v_total, v_tkp, v_tiu, v_twk) > (lb.best_total, lb.best_tkp, lb.best_tiu, lb.best_twk) then v_result else lb.best_result_id end,
        best_total     = case when (v_total, v_tkp, v_tiu, v_twk) > (lb.best_total, lb.best_tkp, lb.best_tiu, lb.best_twk) then v_total else lb.best_total end,
        best_twk       = case when (v_total, v_tkp, v_tiu, v_twk) > (lb.best_total, lb.best_tkp, lb.best_tiu, lb.best_twk) then v_twk else lb.best_twk end,
        best_tiu       = case when (v_total, v_tkp, v_tiu, v_twk) > (lb.best_total, lb.best_tkp, lb.best_tiu, lb.best_twk) then v_tiu else lb.best_tiu end,
        best_tkp       = case when (v_total, v_tkp, v_tiu, v_twk) > (lb.best_total, lb.best_tkp, lb.best_tiu, lb.best_twk) then v_tkp else lb.best_tkp end,
        achieved_at    = case when (v_total, v_tkp, v_tiu, v_twk) > (lb.best_total, lb.best_tkp, lb.best_tiu, lb.best_twk) then now() else lb.achieved_at end
      where student_id = s.student_id and package_id = s.package_id;
    end if;
  end if;

  return v_result;
end $$;

-- Menutup semua sesi yang waktunya habis (dapat dijadwalkan dengan pg_cron)
create or replace function public.finalize_expired_sessions() returns int
language plpgsql security definer set search_path = public as $$
declare r record; n int := 0;
begin
  for r in select id from public.exam_sessions where status = 'berlangsung' and deadline_at < now() - interval '30 seconds' loop
    perform public._finalize_session(r.id, 'waktu_habis');
    n := n + 1;
  end loop;
  return n;
end $$;

-- ---------- Peserta: daftar paket ----------
create or replace function public.list_student_packages() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_student public.students;
begin
  select * into v_student from public.students where id = public.current_student_id();
  if v_student.id is null then raise exception 'Akses ditolak' using errcode = '42501'; end if;

  return coalesce((
    select jsonb_agg(x order by x ->> 'exam_kind', x ->> 'mode' desc, x ->> 'title')
    from (
      select jsonb_build_object(
        'id', p.id, 'title', p.title, 'description', p.description,
        'exam_kind', p.exam_kind, 'mode', p.mode, 'need_type', p.need_type,
        'category', c.name, 'category_code', c.code,
        'question_count', (select count(*) from public.package_questions pq where pq.package_id = p.id),
        'subtests', (select coalesce(jsonb_agg(distinct q.subtest), '[]'::jsonb)
                     from public.package_questions pq join public.questions q on q.id = pq.question_id
                     where pq.package_id = p.id),
        'duration_minutes', case when v_student.is_netra and p.need_type = 'disabilitas'
                                 then coalesce(p.duration_netra_minutes, p.duration_minutes)
                                 else p.duration_minutes end,
        'skb_question_count', p.skb_question_count,
        'attempts', (select count(*) from public.exam_results r where r.package_id = p.id and r.student_id = v_student.id),
        'best_score', (select max(total_score) from public.exam_results r where r.package_id = p.id and r.student_id = v_student.id),
        'max_score', (select max(max_score) from public.exam_results r where r.package_id = p.id and r.student_id = v_student.id),
        'running_session_id', (select id from public.exam_sessions es
                               where es.package_id = p.id and es.student_id = v_student.id and es.status = 'berlangsung'
                                 and es.deadline_at > now())
      ) as x
      from public.exam_packages p
      left join public.exam_categories c on c.id = p.category_id
      where p.is_published
    ) t
  ), '[]'::jsonb);
end $$;

-- ---------- Peserta: memulai / melanjutkan ujian ----------
create or replace function public.start_exam(p_package_id uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_student public.students;
  pkg public.exam_packages;
  v_existing public.exam_sessions;
  v_order uuid[];
  v_dur int;
  v_problems text[];
  v_id uuid;
begin
  select * into v_student from public.students where id = public.current_student_id();
  if v_student.id is null then raise exception 'Hanya peserta dengan kode akses aktif yang dapat memulai ujian' using errcode = '42501'; end if;

  select * into pkg from public.exam_packages where id = p_package_id and is_published;
  if pkg.id is null then raise exception 'Paket tidak ditemukan atau belum diterbitkan'; end if;

  -- pemulihan sesi: lanjutkan sesi yang masih berjalan
  select * into v_existing from public.exam_sessions
   where student_id = v_student.id and package_id = pkg.id and status = 'berlangsung';
  if v_existing.id is not null then
    if v_existing.deadline_at > now() then return v_existing.id; end if;
    perform public._finalize_session(v_existing.id, 'waktu_habis');
  end if;

  v_problems := public._package_problems(pkg.id);
  if array_length(v_problems, 1) > 0 then
    raise exception 'Paket belum siap: %', array_to_string(v_problems, '; ');
  end if;

  select array_agg(pq.question_id order by q.subtest,
                   case when pkg.shuffle_questions then random() else 0 end,
                   pq.position, q.code)
    into v_order
  from public.package_questions pq
  join public.questions q on q.id = pq.question_id
  where pq.package_id = pkg.id;

  v_dur := case when v_student.is_netra and pkg.need_type = 'disabilitas'
                then coalesce(pkg.duration_netra_minutes, pkg.duration_minutes)
                else pkg.duration_minutes end;

  insert into public.exam_sessions (package_id, student_id, need_type, duration_minutes, question_order, deadline_at)
  values (pkg.id, v_student.id, pkg.need_type, v_dur, v_order, now() + make_interval(mins => v_dur))
  returning id into v_id;
  return v_id;
end $$;

-- ---------- Peserta: memuat sesi (tanpa kunci jawaban) ----------
create or replace function public.get_exam_session(p_session_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.exam_sessions;
begin
  select * into s from public.exam_sessions where id = p_session_id;
  if s.id is null or s.student_id is distinct from public.current_student_id() then
    raise exception 'Sesi ujian tidak ditemukan' using errcode = '42501';
  end if;

  if s.status = 'berlangsung' and now() > s.deadline_at then
    perform public._finalize_session(s.id, 'waktu_habis');
    select * into s from public.exam_sessions where id = p_session_id;
  end if;

  if s.status = 'berlangsung' then
    update public.exam_sessions set last_seen_at = now() where id = s.id;
  end if;

  return jsonb_build_object(
    'session', jsonb_build_object(
      'id', s.id, 'status', s.status, 'started_at', s.started_at, 'deadline_at', s.deadline_at,
      'server_now', now(), 'duration_minutes', s.duration_minutes, 'need_type', s.need_type),
    'package', (select jsonb_build_object('id', p.id, 'title', p.title, 'exam_kind', p.exam_kind, 'mode', p.mode)
                from public.exam_packages p where p.id = s.package_id),
    'participant', (select jsonb_build_object('full_name', pr.full_name, 'participant_number', st.participant_number)
                    from public.students st join public.profiles pr on pr.id = st.user_id where st.id = s.student_id),
    'questions', case when s.status = 'berlangsung' then (
        select coalesce(jsonb_agg(jsonb_build_object(
                 'id', q.id, 'number', o.n, 'subtest', q.subtest,
                 'question_text', q.question_text, 'image_url', q.image_url,
                 'options', (select coalesce(jsonb_agg(jsonb_build_object(
                                 'id', ao.id, 'label', ao.label, 'option_text', ao.option_text, 'image_url', ao.image_url)
                               order by ao.label), '[]'::jsonb)
                             from public.answer_options ao where ao.question_id = q.id)
               ) order by o.n), '[]'::jsonb)
        from unnest(s.question_order) with ordinality as o(qid, n)
        join public.questions q on q.id = o.qid)
      else '[]'::jsonb end,
    'answers', (select coalesce(jsonb_agg(jsonb_build_object(
                   'question_id', a.question_id, 'option_id', a.option_id, 'is_doubtful', a.is_doubtful)), '[]'::jsonb)
                from public.student_answers a where a.session_id = s.id),
    'result_id', (select id from public.exam_results where session_id = s.id)
  );
end $$;

-- ---------- Peserta: menyimpan jawaban (satu atau banyak sekaligus) ----------
-- p_answers: [{"question_id": "...", "option_id": "..."|null, "is_doubtful": bool}]
create or replace function public.save_answers(p_session_id uuid, p_answers jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  s public.exam_sessions;
  a jsonb;
  v_q uuid; v_o uuid; v_d boolean;
  n int := 0;
begin
  select * into s from public.exam_sessions where id = p_session_id;
  if s.id is null or s.student_id is distinct from public.current_student_id() then
    raise exception 'Sesi ujian tidak ditemukan' using errcode = '42501';
  end if;
  if s.status <> 'berlangsung' then
    raise exception 'Ujian sudah selesai' using errcode = 'P0001', hint = 'finished';
  end if;
  -- toleransi 20 detik untuk latensi jaringan
  if now() > s.deadline_at + interval '20 seconds' then
    perform public._finalize_session(s.id, 'waktu_habis');
    raise exception 'Waktu ujian telah habis' using errcode = 'P0001', hint = 'finished';
  end if;

  for a in select * from jsonb_array_elements(coalesce(p_answers, '[]'::jsonb)) loop
    v_q := (a ->> 'question_id')::uuid;
    v_o := nullif(a ->> 'option_id', '')::uuid;
    v_d := coalesce((a ->> 'is_doubtful')::boolean, false);

    if not (v_q = any (s.question_order)) then
      raise exception 'Soal tidak termasuk dalam sesi ini';
    end if;
    if v_o is not null and not exists (
      select 1 from public.answer_options where id = v_o and question_id = v_q
    ) then
      raise exception 'Pilihan jawaban tidak valid';
    end if;

    if v_o is null and not v_d then
      delete from public.student_answers where session_id = s.id and question_id = v_q;
    else
      insert into public.student_answers (session_id, question_id, option_id, is_doubtful, answered_at)
      values (s.id, v_q, v_o, v_d, now())
      on conflict (session_id, question_id)
      do update set option_id = excluded.option_id, is_doubtful = excluded.is_doubtful, answered_at = now();
    end if;
    n := n + 1;
  end loop;

  update public.exam_sessions set last_seen_at = now() where id = s.id;
  return jsonb_build_object('saved', n, 'server_now', now());
end $$;

-- ---------- Peserta: mengakhiri ujian ----------
create or replace function public.finish_exam(p_session_id uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare s public.exam_sessions;
begin
  select * into s from public.exam_sessions where id = p_session_id;
  if s.id is null or s.student_id is distinct from public.current_student_id() then
    raise exception 'Sesi ujian tidak ditemukan' using errcode = '42501';
  end if;
  return public._finalize_session(s.id, case when now() > s.deadline_at then 'waktu_habis' else 'peserta' end);
end $$;

-- ---------- Hasil + pembahasan (setelah ujian selesai) ----------
create or replace function public.get_result_review(p_result_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  r public.exam_results;
  s public.exam_sessions;
  pkg public.exam_packages;
  v_can_review boolean;
begin
  select * into r from public.exam_results where id = p_result_id;
  if r.id is null then raise exception 'Hasil tidak ditemukan' using errcode = '42501'; end if;

  if not (public.is_super_admin()
          or r.student_id = public.current_student_id()
          or public.teacher_has_student(r.student_id)) then
    raise exception 'Hasil tidak ditemukan' using errcode = '42501';
  end if;

  select * into s from public.exam_sessions where id = r.session_id;
  select * into pkg from public.exam_packages where id = r.package_id;
  v_can_review := s.status = 'selesai' and (pkg.show_review or public.current_app_role() in ('super_admin', 'guru'));

  return jsonb_build_object(
    'result', to_jsonb(r),
    'package', jsonb_build_object('id', pkg.id, 'title', pkg.title, 'exam_kind', pkg.exam_kind, 'mode', pkg.mode,
                                  'need_type', pkg.need_type, 'show_review', pkg.show_review),
    'session', jsonb_build_object('started_at', s.started_at, 'finished_at', s.finished_at,
                                  'finish_reason', s.finish_reason, 'duration_minutes', s.duration_minutes),
    'participant', (select jsonb_build_object('full_name', pr.full_name, 'participant_number', st.participant_number,
                                              'study_group', st.study_group)
                    from public.students st join public.profiles pr on pr.id = st.user_id where st.id = r.student_id),
    'passing', (select coalesce(jsonb_agg(to_jsonb(g) order by g.need_type), '[]'::jsonb) from public.passing_grade_settings g),
    'review', case when v_can_review then (
      select coalesce(jsonb_agg(jsonb_build_object(
               'number', o.n, 'id', q.id, 'code', q.code, 'subtest', q.subtest,
               'materi', q.materi, 'submateri', q.submateri,
               'question_text', q.question_text, 'image_url', q.image_url,
               'chosen_option_id', a.option_id, 'is_doubtful', coalesce(a.is_doubtful, false),
               'options', (select coalesce(jsonb_agg(jsonb_build_object(
                               'id', ao.id, 'label', ao.label, 'option_text', ao.option_text,
                               'image_url', ao.image_url, 'weight', ao.weight) order by ao.label), '[]'::jsonb)
                           from public.answer_options ao where ao.question_id = q.id),
               'explanation', (select e.content from public.explanations e where e.question_id = q.id),
               'explanation_image_url', (select e.image_url from public.explanations e where e.question_id = q.id)
             ) order by o.n), '[]'::jsonb)
      from unnest(s.question_order) with ordinality as o(qid, n)
      join public.questions q on q.id = o.qid
      left join public.student_answers a on a.session_id = s.id and a.question_id = q.id)
    else null end
  );
end $$;

-- ---------- Leaderboard (nilai tertinggi; seri: TKP, TIU, TWK) ----------
create or replace function public.get_leaderboard(
  p_package_id uuid default null,
  p_from timestamptz default null,
  p_to timestamptz default null,
  p_group text default null,
  p_only_mine boolean default false
) returns table (
  rank bigint, student_id uuid, full_name text, study_group text,
  best_total int, score_twk int, score_tiu int, score_tkp int,
  attempts bigint, best_at timestamptz, is_me boolean
)
language sql stable security definer set search_path = public as $$
  with allowed as (
    select public.current_app_role() is not null as ok
  ), r as (
    select er.*
    from public.exam_results er
    join public.students st on st.id = er.student_id
    where (select ok from allowed)
      and er.exam_kind = 'SKD' and er.mode = 'simulasi'
      and (p_package_id is null or er.package_id = p_package_id)
      and (p_from is null or er.finished_at >= p_from)
      and (p_to is null or er.finished_at < p_to)
      and (p_group is null or st.study_group = p_group)
      and (not p_only_mine or st.teacher_id = public.current_teacher_id())
  ), best as (
    select distinct on (r.student_id) r.student_id, r.total_score, r.score_twk, r.score_tiu, r.score_tkp, r.finished_at
    from r
    order by r.student_id, r.total_score desc, r.score_tkp desc, r.score_tiu desc, r.score_twk desc, r.finished_at asc
  ), cnt as (
    select r.student_id, count(*) as c from r group by r.student_id
  )
  select rank() over (order by b.total_score desc, b.score_tkp desc, b.score_tiu desc, b.score_twk desc),
         b.student_id, pr.full_name, st.study_group,
         b.total_score, b.score_twk, b.score_tiu, b.score_tkp,
         cnt.c, b.finished_at,
         b.student_id = public.current_student_id()
  from best b
  join cnt on cnt.student_id = b.student_id
  join public.students st on st.id = b.student_id
  join public.profiles pr on pr.id = st.user_id
  order by 1, pr.full_name
  limit 1000
$$;

create or replace function public.list_study_groups() returns text[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct study_group order by study_group), '{}')
  from public.students
  where study_group is not null and public.current_app_role() is not null
$$;

create or replace function public.list_ranking_packages() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'title', title) order by title), '[]'::jsonb)
  from public.exam_packages
  where exam_kind = 'SKD' and mode = 'simulasi' and public.current_app_role() is not null
    and (is_published or public.is_super_admin())
$$;

-- ---------- Dashboard super admin ----------
create or replace function public.admin_dashboard_stats() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_super_admin() then raise exception 'Akses ditolak' using errcode = '42501'; end if;
  return jsonb_build_object(
    'students', (select count(*) from public.students),
    'teachers', (select count(*) from public.teachers),
    'packages_skd', (select count(*) from public.exam_packages where exam_kind = 'SKD'),
    'packages_skb', (select count(*) from public.exam_packages where exam_kind = 'SKB'),
    'question_banks', (select count(*) from public.question_banks),
    'questions', (select count(*) from public.questions),
    'sessions_done', (select count(*) from public.exam_results),
    'sessions_running', (select count(*) from public.exam_sessions where status = 'berlangsung' and deadline_at > now()),
    'avg_skd', (select round(avg(total_score)::numeric, 1) from public.exam_results where exam_kind = 'SKD' and mode = 'simulasi'),
    'avg_skb', (select round(avg(total_score)::numeric, 1) from public.exam_results where exam_kind = 'SKB'),
    'students_passed', (select count(distinct student_id) from public.exam_results where passed is true),
    'students_not_passed', (select count(distinct r.student_id) from public.exam_results r
                            where r.passed is false
                              and not exists (select 1 from public.exam_results r2 where r2.student_id = r.student_id and r2.passed is true)),
    'active_codes', (select count(*) from public.access_codes where is_active and (expires_at is null or expires_at > now())),
    'recent', (select coalesce(jsonb_agg(x order by (x ->> 'finished_at') desc), '[]'::jsonb) from (
        select jsonb_build_object('id', r.id, 'full_name', pr.full_name, 'package', p.title,
                                  'total_score', r.total_score, 'max_score', r.max_score,
                                  'passed', r.passed, 'finished_at', r.finished_at) as x
        from public.exam_results r
        join public.students st on st.id = r.student_id
        join public.profiles pr on pr.id = st.user_id
        join public.exam_packages p on p.id = r.package_id
        order by r.finished_at desc limit 8) t)
  );
end $$;

-- ---------- Bootstrap super admin (jalankan dari SQL Editor) ----------
create or replace function public.make_super_admin(p_email text, p_full_name text default 'Super Admin') returns void
language plpgsql security definer set search_path = public as $$
declare v_uid uuid;
begin
  select id into v_uid from auth.users where lower(email) = lower(trim(p_email));
  if v_uid is null then raise exception 'Akun % belum ada. Buat dulu di Authentication > Users.', p_email; end if;
  insert into public.profiles (id, full_name, email) values (v_uid, p_full_name, lower(trim(p_email)))
    on conflict (id) do update set full_name = excluded.full_name;
  insert into public.user_roles (user_id, role) values (v_uid, 'super_admin')
    on conflict (user_id) do update set role = 'super_admin';
end $$;

-- ---------- Hak eksekusi ----------
revoke execute on all functions in schema public from public, anon;
grant execute on function public.participant_login_email(text, text) to anon, authenticated;
grant execute on function
  public.current_app_role(), public.is_super_admin(), public.current_teacher_id(), public.current_student_id(),
  public.teacher_has_student(uuid), public.get_my_account(), public.evaluate_passing(public.need_type, int, int, int),
  public.validate_package(uuid), public.list_student_packages(), public.start_exam(uuid), public.get_exam_session(uuid),
  public.save_answers(uuid, jsonb), public.finish_exam(uuid), public.get_result_review(uuid),
  public.get_leaderboard(uuid, timestamptz, timestamptz, text, boolean), public.list_study_groups(),
  public.list_ranking_packages(), public.admin_dashboard_stats(), public.normalize_name(text)
to authenticated;
-- fungsi internal hanya untuk pemilik database / service role
revoke execute on function public._finalize_session(uuid, text), public._package_problems(uuid),
  public.finalize_expired_sessions(), public.make_super_admin(text, text) from authenticated;
