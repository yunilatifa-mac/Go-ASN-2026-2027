// Uji query frontend terhadap PostgREST lokal (mesin API Supabase) dengan JWT per peran.
// Jalankan: node tools/test/api_test.mjs  (PostgREST di http://localhost:3399)
import crypto from "node:crypto";
import { PostgrestClient } from "@supabase/postgrest-js";

const URL = process.env.PGRST_URL ?? "http://localhost:3399";
const SECRET = "goasn-local-test-secret-goasn-local-test-secret-1234";
const b64 = (o) => Buffer.from(JSON.stringify(o)).toString("base64url");
function jwt(sub) {
  const head = b64({ alg: "HS256", typ: "JWT" });
  const body = b64({ sub, role: "authenticated", exp: Math.floor(Date.now() / 1000) + 3600 });
  const sig = crypto.createHmac("sha256", SECRET).update(`${head}.${body}`).digest("base64url");
  return `${head}.${body}.${sig}`;
}
const client = (sub) => new PostgrestClient(URL, { headers: { Authorization: `Bearer ${jwt(sub)}` } });

const ADMIN = "00000000-0000-0000-0000-0000000000a1";
const GURU1 = "00000000-0000-0000-0000-0000000000b1";
const BUDI = "00000000-0000-0000-0000-0000000000c2";
let failures = 0;
function check(name, cond, extra = "") {
  console.log(`${cond ? "OK  " : "GAGAL"} ${name}${extra ? " — " + extra : ""}`);
  if (!cond) failures++;
}
async function q(name, p) {
  const r = await p;
  if (r.error) { console.log(`GAGAL ${name}: ${r.error.message}`); failures++; return null; }
  return r;
}

// ---------- Admin ----------
const admin = client(ADMIN);
let r = await q("admin: teachers+profiles", admin.from("teachers").select("id, user_id, institution, specialty, profiles(full_name, email, phone)"));
check("admin melihat 2 guru dengan nama", r?.data.length === 2 && !!r.data[0].profiles?.full_name);
r = await q("admin: students+profiles+access_codes", admin.from("students").select("id, user_id, teacher_id, participant_number, study_group, is_netra, is_kdkmp_knmp, tpk_score, created_at, profiles(full_name, phone), access_codes(code, is_active, expires_at, last_used_at)").order("created_at", { ascending: false }));
check("kode akses tertanam sebagai objek", r?.data.length === 2 && typeof r.data[0].access_codes?.code === "string", JSON.stringify(r?.data[0].access_codes));
r = await q("admin: packages+count", admin.from("exam_packages").select("*, package_questions(count), exam_categories(name)").order("created_at", { ascending: false }));
const sim = r?.data.find((p) => p.title.startsWith("Simulasi SKD"));
check("jumlah soal paket simulasi = 110", sim?.package_questions?.[0]?.count === 110);
r = await q("admin: banks+count", admin.from("question_banks").select("*, questions(count)").order("created_at"));
check("bank soal awal berisi 110 soal", r?.data.some((b) => b.questions?.[0]?.count === 110));
r = await q("admin: questions page+or filter", admin.from("questions").select("*, answer_options(label, weight)", { count: "exact" }).order("code").range(0, 49).or("code.ilike.%TKP%,question_text.ilike.%TKP%,submateri.ilike.%TKP%"));
check("pencarian soal TKP (count exact)", r?.count === 45, `count=${r?.count}`);
r = await q("admin: export bank", admin.from("questions").select("*, answer_options(label, option_text, weight), explanations(content)").order("code").range(0, 9999).eq("subtest", "TWK"));
check("ekspor TWK menyertakan pembahasan (objek)", r?.data.length === 30 && typeof r.data[0].explanations?.content === "string");
r = await q("admin: results inner+ilike", admin.from("exam_results").select("*, exam_packages(title), students!inner(participant_number, study_group, profiles!inner(full_name))", { count: "exact" })
  .order("finished_at", { ascending: false }).ilike("students.profiles.full_name", "%siti%").range(0, 49));
check("filter hasil berdasarkan nama peserta", r?.count === 2, `count=${r?.count}`);
r = await q("admin: dashboard", admin.rpc("admin_dashboard_stats"));
check("statistik admin", r?.data?.students === 2 && Array.isArray(r.data.recent));
r = await q("admin: validate package", admin.rpc("validate_package", { p_package_id: sim.id }));
check("paket simulasi valid", Array.isArray(r?.data) && r.data.length === 0, JSON.stringify(r?.data));
r = await q("admin: next code", admin.from("questions").select("code").like("code", "TWK-%").order("code", { ascending: false }).limit(50));
check("cari kode terakhir TWK", r?.data[0]?.code === "TWK-0030");

// editor soal: insert + upsert opsi + pembahasan
const bank = (await admin.from("question_banks").select("id").eq("exam_kind", "SKD").limit(1)).data[0];
r = await q("admin: insert soal", admin.from("questions").insert({ bank_id: bank.id, code: "TWK-0031", subtest: "TWK", materi: "Nasionalisme", submateri: "Identitas nasional", difficulty: "mudah", question_text: "Uji?" }).select("id").single());
const qid = r?.data.id;
r = await q("admin: upsert opsi", admin.from("answer_options").upsert(["A", "B", "C", "D", "E"].map((l) => ({ question_id: qid, label: l, option_text: `Opsi ${l}`, image_url: null, weight: l === "C" ? 5 : 0 })), { onConflict: "question_id,label" }));
r = await q("admin: upsert opsi ulang (ubah kunci)", admin.from("answer_options").upsert(["A", "B", "C", "D", "E"].map((l) => ({ question_id: qid, label: l, option_text: `Opsi ${l}`, image_url: null, weight: l === "A" ? 5 : 0 })), { onConflict: "question_id,label" }));
r = await q("admin: upsert pembahasan", admin.from("explanations").upsert({ question_id: qid, content: "Karena A.", image_url: null }, { onConflict: "question_id" }));
r = await q("cek opsi", admin.from("answer_options").select("label, weight").eq("question_id", qid));
check("upsert tidak menggandakan opsi", r?.data.length === 5 && r.data.find((o) => o.label === "A").weight === 5);

// paket baru tanpa soal tidak bisa terbit
r = await q("admin: paket baru", admin.from("exam_packages").insert({ title: "Paket uji API", exam_kind: "SKD", mode: "simulasi", need_type: "cum_laude", duration_minutes: 100, duration_netra_minutes: 130 }).select("id").single());
const newPkg = r?.data.id;
const pub = await admin.from("exam_packages").update({ is_published: true }).eq("id", newPkg);
check("paket kosong ditolak saat terbit", /belum berisi soal/.test(pub.error?.message ?? ""), pub.error?.message?.slice(0, 80));
const ids = (await admin.from("questions").select("id").eq("bank_id", bank.id).neq("code", "TWK-0031")).data.map((x) => x.id);
r = await q("admin: isi paket", admin.from("package_questions").insert(ids.map((id, i) => ({ package_id: newPkg, question_id: id, position: i + 1 }))));
r = await q("admin: terbitkan", admin.from("exam_packages").update({ is_published: true }).eq("id", newPkg));
check("paket 110 soal berhasil diterbitkan", !!r);

// pengaturan
r = await q("admin: baca pengaturan", admin.from("passing_grade_settings").select("*"));
check("6 jenis kebutuhan passing grade", r?.data.length === 6);

// ---------- Peserta (Budi) ----------
const budi = client(BUDI);
r = await q("peserta: akun", budi.rpc("get_my_account"));
check("akun peserta", r?.data.role === "peserta" && r.data.student?.teacher_name === "Guru Dua", JSON.stringify(r?.data.student));
const leak = await budi.from("answer_options").select("*");
check("peserta tidak dapat membaca kunci", (leak.data ?? []).length === 0);
const leak2 = await budi.from("access_codes").select("*");
check("peserta tidak dapat membaca kode akses", (leak2.data ?? []).length === 0);
r = await q("peserta: paket", budi.rpc("list_student_packages"));
const target = r?.data.find((p) => p.id === newPkg);
check("paket cum laude terlihat", !!target && target.question_count === 110);
r = await q("peserta: mulai", budi.rpc("start_exam", { p_package_id: newPkg }));
const sid = r?.data;
r = await q("peserta: sesi", budi.rpc("get_exam_session", { p_session_id: sid }));
const qs = r?.data.questions ?? [];
check("sesi berisi 110 soal tanpa bobot", qs.length === 110 && !JSON.stringify(r.data).includes("weight"));
// jawab: TWK semua benar? kita tidak tahu kunci -> jawab A untuk semua
const answers = qs.map((x) => ({ question_id: x.id, option_id: x.options[0].id, is_doubtful: false }));
r = await q("peserta: simpan", budi.rpc("save_answers", { p_session_id: sid, p_answers: answers }));
check("110 jawaban tersimpan", r?.data.saved === 110);
r = await q("peserta: selesai", budi.rpc("finish_exam", { p_session_id: sid }));
const rid = r?.data;
r = await q("peserta: hasil", budi.from("exam_results").select("*, exam_packages(title)").order("finished_at", { ascending: true }));
const mine = r?.data.find((x) => x.id === rid);
check("hasil tersimpan dengan kategori cum laude", mine?.need_type === "cum_laude" && mine.pass_detail?.rule === "total_and_tiu", `total=${mine?.total_score}`);
r = await q("peserta: review", budi.rpc("get_result_review", { p_result_id: rid }));
check("review berisi kunci setelah selesai", r?.data.review?.length === 110 && r.data.review[0].options[0].weight !== undefined);
r = await q("peserta: leaderboard", budi.rpc("get_leaderboard", {}));
check("leaderboard menandai peserta", r?.data.some((x) => x.is_me));
r = await q("peserta: leaderboard filter", budi.rpc("get_leaderboard", { p_package_id: newPkg, p_from: null, p_to: null, p_group: "Kelas B", p_only_mine: false }));
check("filter paket & kelompok", r?.data.length === 1 && r.data[0].full_name === "Budi Santoso");
r = await q("peserta: grup", budi.rpc("list_study_groups"));
check("daftar kelompok", r?.data.length === 2);
const siti = await budi.from("exam_results").select("id").eq("student_id", "20000000-0000-0000-0000-000000000001");
check("peserta tidak melihat hasil peserta lain", (siti.data ?? []).length === 0);
const hack = await budi.rpc("get_result_review", { p_result_id: (await admin.from("exam_results").select("id").eq("student_id", "20000000-0000-0000-0000-000000000001").limit(1)).data[0].id });
check("review hasil peserta lain ditolak", !!hack.error);

// ---------- Guru 1 ----------
const guru = client(GURU1);
r = await q("guru: akun", guru.rpc("get_my_account"));
const tid = r?.data.teacher_id;
r = await q("guru: students", guru.from("students").select("id, participant_number, study_group, profiles(full_name)").eq("teacher_id", tid));
check("guru1 melihat 1 peserta dengan nama", r?.data.length === 1 && r.data[0].profiles?.full_name === "Siti  Rahmawati");
r = await q("guru: results", guru.from("exam_results").select("*, exam_packages(title)").order("finished_at", { ascending: true }));
check("guru1 tidak melihat hasil Budi", r?.data.every((x) => x.student_id === "20000000-0000-0000-0000-000000000001"));
r = await q("guru: detail", guru.from("students").select("id, participant_number, study_group, is_netra, is_kdkmp_knmp, tpk_score, profiles(full_name)").eq("id", "20000000-0000-0000-0000-000000000002").maybeSingle());
check("guru1 tidak bisa membuka peserta guru lain", r?.data === null);
r = await q("guru: ranking hanya milik saya", guru.rpc("get_leaderboard", { p_package_id: null, p_from: null, p_to: null, p_group: null, p_only_mine: true }));
check("ranking guru terbatas", r?.data.every((x) => x.full_name.startsWith("Siti")));
r = await q("guru: paket", guru.rpc("list_ranking_packages"));
check("guru melihat daftar paket ranking", r?.data.length >= 2);
const gw = await guru.from("questions").select("id").limit(1);
check("guru tidak membaca bank soal", (gw.data ?? []).length === 0);
const gu = await guru.from("exam_results").update({ total_score: 550 }).neq("id", "00000000-0000-0000-0000-000000000000").select();
check("guru tidak bisa mengubah nilai", (gu.data ?? []).length === 0);

console.log(failures ? `\n${failures} uji GAGAL` : "\nSemua uji API lulus");
process.exit(failures ? 1 : 0);
