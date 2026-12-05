import clsx from "clsx";
import { AlertTriangle, ChevronLeft, ChevronRight, CloudOff, Flag, Grid3x3, Loader2, Save, Send, Timer } from "lucide-react";
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { useNavigate, useParams } from "react-router-dom";
import { Markdown, QuestionImage } from "@/components/Markdown";
import { Alert, Button, ErrorState, Loading, Modal } from "@/components/ui";
import { fmtClock } from "@/lib/format";
import { errorMessage, rpc } from "@/lib/supabase";
import type { SessionData, Subtest } from "@/lib/types";

interface Ans { option_id: string | null; is_doubtful: boolean }
type SaveState = "saved" | "saving" | "offline";

const pendingKey = (sid: string) => `goasn:pending:${sid}`;
const posKey = (sid: string) => `goasn:pos:${sid}`;

function isFinishedError(e: unknown) {
  const err = e as { hint?: string; message?: string };
  return err?.hint === "finished" || /sudah selesai|telah habis/i.test(err?.message ?? "");
}

export default function Exam() {
  const { sessionId = "" } = useParams();
  const navigate = useNavigate();
  const [data, setData] = useState<SessionData | null>(null);
  const [loadError, setLoadError] = useState<string | null>(null);
  const [answers, setAnswers] = useState<Record<string, Ans>>({});
  const [idx, setIdx] = useState(0);
  const [remaining, setRemaining] = useState<number>(0);
  const [saveState, setSaveState] = useState<SaveState>("saved");
  const [warning, setWarning] = useState<string | null>(null);
  const [confirmOpen, setConfirmOpen] = useState(false);
  const [navOpen, setNavOpen] = useState(false);
  const [finishing, setFinishing] = useState(false);
  const [finishError, setFinishError] = useState<string | null>(null);

  const offsetRef = useRef(0);
  const deadlineRef = useRef(0);
  const pendingRef = useRef<Map<string, Ans>>(new Map());
  const flushingRef = useRef(false);
  const retryRef = useRef<number | null>(null);
  const debounceRef = useRef<number | null>(null);
  const finishingRef = useRef(false);
  const warnedRef = useRef<{ ten: boolean; five: boolean }>({ ten: false, five: false });
  const lastFinishRef = useRef(0);

  const persistPending = useCallback(() => {
    try {
      const obj = Object.fromEntries(pendingRef.current.entries());
      if (pendingRef.current.size) localStorage.setItem(pendingKey(sessionId), JSON.stringify(obj));
      else localStorage.removeItem(pendingKey(sessionId));
    } catch { /* penyimpanan lokal penuh/terblokir */ }
  }, [sessionId]);

  const goToResult = useCallback(async () => {
    try {
      const d = await rpc<SessionData>("get_exam_session", { p_session_id: sessionId });
      localStorage.removeItem(pendingKey(sessionId));
      localStorage.removeItem(posKey(sessionId));
      if (d.result_id) navigate(`/peserta/hasil/${d.result_id}?selesai=1`, { replace: true });
      else navigate("/peserta/riwayat", { replace: true });
    } catch {
      navigate("/peserta/riwayat", { replace: true });
    }
  }, [navigate, sessionId]);

  // ---------- Simpan otomatis ----------
  const flush = useCallback(async (): Promise<boolean> => {
    if (flushingRef.current) return false;
    if (pendingRef.current.size === 0) { setSaveState("saved"); return true; }
    flushingRef.current = true;
    setSaveState("saving");
    const snapshot = new Map(pendingRef.current);
    const payload = [...snapshot.entries()].map(([question_id, a]) => ({ question_id, ...a }));
    try {
      await rpc("save_answers", { p_session_id: sessionId, p_answers: payload });
      for (const [qid, a] of snapshot) {
        const cur = pendingRef.current.get(qid);
        if (cur && cur.option_id === a.option_id && cur.is_doubtful === a.is_doubtful) pendingRef.current.delete(qid);
      }
      persistPending();
      setSaveState(pendingRef.current.size ? "saving" : "saved");
      flushingRef.current = false;
      if (pendingRef.current.size) window.setTimeout(() => flush(), 200);
      return true;
    } catch (e) {
      flushingRef.current = false;
      if (isFinishedError(e)) {
        pendingRef.current.clear();
        persistPending();
        await goToResult();
        return false;
      }
      setSaveState("offline");
      if (retryRef.current) window.clearTimeout(retryRef.current);
      retryRef.current = window.setTimeout(() => flush(), 5000);
      return false;
    }
  }, [goToResult, persistPending, sessionId]);

  const queue = useCallback((qid: string, a: Ans) => {
    pendingRef.current.set(qid, a);
    persistPending();
    setSaveState("saving");
    if (debounceRef.current) window.clearTimeout(debounceRef.current);
    debounceRef.current = window.setTimeout(() => flush(), 350);
  }, [flush, persistPending]);

  // ---------- Memuat sesi (termasuk pemulihan) ----------
  useEffect(() => {
    let cancelled = false;
    (async () => {
      try {
        const d = await rpc<SessionData>("get_exam_session", { p_session_id: sessionId });
        if (cancelled) return;
        if (d.session.status === "selesai") {
          localStorage.removeItem(pendingKey(sessionId));
          navigate(d.result_id ? `/peserta/hasil/${d.result_id}` : "/peserta/riwayat", { replace: true });
          return;
        }
        offsetRef.current = new Date(d.session.server_now).getTime() - Date.now();
        deadlineRef.current = new Date(d.session.deadline_at).getTime();
        const map: Record<string, Ans> = {};
        for (const a of d.answers) map[a.question_id] = { option_id: a.option_id, is_doubtful: a.is_doubtful };
        // jawaban yang belum terkirim (mis. koneksi putus) dipulihkan dari perangkat
        try {
          const raw = localStorage.getItem(pendingKey(sessionId));
          if (raw) {
            const local = JSON.parse(raw) as Record<string, Ans>;
            const valid = new Set(d.questions.map((q) => q.id));
            for (const [qid, a] of Object.entries(local)) {
              if (!valid.has(qid)) continue;
              map[qid] = a;
              pendingRef.current.set(qid, a);
            }
          }
          const pos = Number(localStorage.getItem(posKey(sessionId)));
          if (pos > 0 && pos < d.questions.length) setIdx(pos);
        } catch { /* abaikan */ }
        setAnswers(map);
        setData(d);
        setRemaining(deadlineRef.current - (Date.now() + offsetRef.current));
        if (pendingRef.current.size) flush();
      } catch (e) {
        if (!cancelled) setLoadError(errorMessage(e));
      }
    })();
    return () => { cancelled = true; };
  }, [flush, navigate, sessionId]);

  // ---------- Mengakhiri ujian ----------
  const finish = useCallback(async () => {
    if (finishingRef.current) return;
    finishingRef.current = true;
    lastFinishRef.current = Date.now();
    setFinishing(true);
    setFinishError(null);
    try {
      if (pendingRef.current.size) await flush();
      const rid = await rpc<string>("finish_exam", { p_session_id: sessionId });
      localStorage.removeItem(pendingKey(sessionId));
      localStorage.removeItem(posKey(sessionId));
      navigate(`/peserta/hasil/${rid}?selesai=1`, { replace: true });
    } catch (e) {
      if (isFinishedError(e)) { await goToResult(); return; }
      finishingRef.current = false;
      setFinishing(false);
      setFinishError(`${errorMessage(e)} Jawaban Anda tetap tersimpan. Bila waktu habis, sistem mencoba lagi otomatis.`);
    }
  }, [flush, goToResult, navigate, sessionId]);

  // ---------- Timer hitung mundur ----------
  useEffect(() => {
    if (!data) return;
    const tick = () => {
      const rem = deadlineRef.current - (Date.now() + offsetRef.current);
      setRemaining(rem);
      if (rem <= 10 * 60_000 && rem > 5 * 60_000 && !warnedRef.current.ten) {
        warnedRef.current.ten = true;
        setWarning("Waktu tersisa 10 menit. Periksa kembali soal yang belum dijawab atau ditandai ragu-ragu.");
      }
      if (rem <= 5 * 60_000 && rem > 0 && !warnedRef.current.five) {
        warnedRef.current.five = true;
        warnedRef.current.ten = true;
        setWarning("Waktu tersisa 5 menit! Ujian akan berakhir otomatis ketika waktu habis.");
      }
      if (rem <= 0 && !finishingRef.current && Date.now() - lastFinishRef.current > 5000) finish();
    };
    tick();
    const t = window.setInterval(tick, 1000);
    return () => window.clearInterval(t);
  }, [data, finish]);

  // ---------- Koneksi kembali & peringatan menutup tab ----------
  useEffect(() => {
    const online = () => flush();
    const before = (e: BeforeUnloadEvent) => {
      if (!finishingRef.current) { e.preventDefault(); e.returnValue = ""; }
    };
    window.addEventListener("online", online);
    window.addEventListener("beforeunload", before);
    return () => { window.removeEventListener("online", online); window.removeEventListener("beforeunload", before); };
  }, [flush]);

  useEffect(() => {
    try { localStorage.setItem(posKey(sessionId), String(idx)); } catch { /* abaikan */ }
    window.scrollTo({ top: 0 });
  }, [idx, sessionId]);

  const questions = data?.questions ?? [];
  const q = questions[idx];
  const stats = useMemo(() => {
    let answered = 0, doubtful = 0;
    for (const qq of questions) {
      const a = answers[qq.id];
      if (a?.option_id) answered++;
      if (a?.is_doubtful) doubtful++;
    }
    return { answered, doubtful, blank: questions.length - answered };
  }, [answers, questions]);

  const choose = (optionId: string) => {
    if (!q || finishing) return;
    const cur = answers[q.id];
    const next: Ans = { option_id: optionId, is_doubtful: cur?.is_doubtful ?? false };
    setAnswers((s) => ({ ...s, [q.id]: next }));
    queue(q.id, next);
  };
  const toggleDoubt = () => {
    if (!q || finishing) return;
    const cur = answers[q.id] ?? { option_id: null, is_doubtful: false };
    const next = { ...cur, is_doubtful: !cur.is_doubtful };
    setAnswers((s) => ({ ...s, [q.id]: next }));
    queue(q.id, next);
  };
  const clearAnswer = () => {
    if (!q || finishing) return;
    const next = { option_id: null, is_doubtful: answers[q.id]?.is_doubtful ?? false };
    setAnswers((s) => ({ ...s, [q.id]: next }));
    queue(q.id, next);
  };

  // pintasan papan ketik: A–E memilih, panah kiri/kanan berpindah soal
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (confirmOpen || navOpen || !q || (e.target as HTMLElement)?.tagName === "INPUT") return;
      if (e.key === "ArrowRight") setIdx((i) => Math.min(questions.length - 1, i + 1));
      else if (e.key === "ArrowLeft") setIdx((i) => Math.max(0, i - 1));
      else {
        const opt = q.options.find((o) => o.label.toLowerCase() === e.key.toLowerCase());
        if (opt) choose(opt.id);
      }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  });

  if (loadError) return <div className="mx-auto max-w-lg p-8"><ErrorState message={loadError} onRetry={() => window.location.reload()} /></div>;
  if (!data || !q) return <div className="min-h-screen"><Loading label="Menyiapkan soal ujian…" /></div>;

  const danger = remaining <= 5 * 60_000;
  const groups = (["TWK", "TIU", "TKP", "SKB"] as Subtest[])
    .map((s) => ({ s, items: questions.map((qq, i) => ({ qq, i })).filter((x) => x.qq.subtest === s) }))
    .filter((g) => g.items.length);

  const navGrid = (
    <div className="space-y-4">
      <div className="grid grid-cols-3 gap-2 text-center text-xs">
        <div className="rounded-lg bg-emerald-50 p-2"><div className="text-lg font-bold text-emerald-700">{stats.answered}</div>Dijawab</div>
        <div className="rounded-lg bg-gold-50 p-2"><div className="text-lg font-bold text-gold-700">{stats.doubtful}</div>Ragu-ragu</div>
        <div className="rounded-lg bg-slate-100 p-2"><div className="text-lg font-bold text-slate-700">{stats.blank}</div>Belum</div>
      </div>
      {groups.map((g) => (
        <div key={g.s}>
          <div className="mb-2 text-xs font-bold uppercase tracking-wide text-slate-500">{g.s}</div>
          <div className="grid grid-cols-6 gap-1.5 sm:grid-cols-8 lg:grid-cols-6">
            {g.items.map(({ qq, i }) => {
              const a = answers[qq.id];
              return (
                <button key={qq.id} onClick={() => { setIdx(i); setNavOpen(false); }}
                  aria-label={`Soal ${i + 1}${a?.option_id ? ", sudah dijawab" : ", belum dijawab"}${a?.is_doubtful ? ", ragu-ragu" : ""}`}
                  className={clsx(
                    "h-9 rounded-lg border text-xs font-bold transition",
                    a?.is_doubtful ? "border-gold bg-gold text-navy" : a?.option_id ? "border-emerald-500 bg-emerald-500 text-white" : "border-slate-300 bg-white text-slate-600 hover:border-royal",
                    i === idx && "ring-2 ring-royal ring-offset-1",
                  )}>
                  {i + 1}
                </button>
              );
            })}
          </div>
        </div>
      ))}
      <div className="flex flex-wrap gap-3 text-[11px] text-slate-500">
        <span className="flex items-center gap-1"><span className="h-3 w-3 rounded bg-emerald-500" /> Dijawab</span>
        <span className="flex items-center gap-1"><span className="h-3 w-3 rounded bg-gold" /> Ragu-ragu</span>
        <span className="flex items-center gap-1"><span className="h-3 w-3 rounded border border-slate-300 bg-white" /> Belum dijawab</span>
      </div>
    </div>
  );

  const chosen = answers[q.id]?.option_id ?? null;
  const doubtful = answers[q.id]?.is_doubtful ?? false;

  return (
    <div className="min-h-screen bg-canvas">
      {/* Kepala ujian */}
      <header className="sticky top-0 z-30 bg-navy text-white shadow-lg">
        <div className="mx-auto flex max-w-7xl items-center justify-between gap-3 px-4 py-3">
          <div className="min-w-0">
            <div className="truncate text-sm font-bold sm:text-base">{data.package.title}</div>
            <div className="truncate text-xs text-white/70">
              {data.participant.full_name}{data.participant.participant_number ? ` · No. ${data.participant.participant_number}` : ""}
            </div>
          </div>
          <div className="flex shrink-0 items-center gap-3">
            <span className={clsx("hidden items-center gap-1 text-xs sm:flex",
              saveState === "offline" ? "text-red-300" : saveState === "saving" ? "text-white/70" : "text-emerald-300")}>
              {saveState === "offline" ? <CloudOff className="h-4 w-4" /> : saveState === "saving" ? <Loader2 className="h-4 w-4 animate-spin" /> : <Save className="h-4 w-4" />}
              {saveState === "offline" ? "Offline – tersimpan di perangkat" : saveState === "saving" ? "Menyimpan…" : "Tersimpan"}
            </span>
            <div className={clsx("flex items-center gap-2 rounded-xl px-3 py-1.5 font-mono text-lg font-bold tabular-nums",
              danger ? "animate-pulse bg-red-600" : "bg-white/10")} aria-live="off" aria-label="Sisa waktu">
              <Timer className="hidden h-5 w-5 sm:block" /> {fmtClock(remaining)}
            </div>
          </div>
        </div>
      </header>

      {saveState === "offline" && (
        <div className="bg-red-50 px-4 py-2 text-center text-sm text-red-700 sm:hidden">
          Koneksi terputus. Jawaban disimpan di perangkat dan dikirim otomatis saat tersambung.
        </div>
      )}

      <div className="mx-auto grid max-w-7xl gap-5 px-4 py-5 lg:grid-cols-[1fr_330px]">
        <section>
          {warning && (
            <Alert tone="warning" className="mb-4 flex items-start justify-between gap-3">
              <span className="flex items-start gap-2"><AlertTriangle className="mt-0.5 h-4 w-4 shrink-0" />{warning}</span>
              <button className="font-semibold" onClick={() => setWarning(null)}>Tutup</button>
            </Alert>
          )}
          <div className="rounded-2xl border border-slate-200/70 bg-white p-5 shadow-soft sm:p-7">
            <div className="mb-4 flex flex-wrap items-center justify-between gap-2">
              <div className="flex items-center gap-2">
                <span className="rounded-lg bg-navy px-3 py-1 text-sm font-bold text-white">Soal {idx + 1}</span>
                <span className="text-sm text-slate-500">dari {questions.length}</span>
                <span className="rounded-lg bg-royal-50 px-2 py-0.5 text-xs font-bold text-royal">{q.subtest}</span>
              </div>
              {doubtful && <span className="rounded-lg bg-gold-50 px-2 py-0.5 text-xs font-bold text-gold-700">Ditandai ragu-ragu</span>}
            </div>

            <Markdown className="text-base sm:text-[17px]">{q.question_text}</Markdown>
            <QuestionImage src={q.image_url} alt={`Gambar soal ${idx + 1}`} />

            <div className="mt-5 space-y-2.5" role="radiogroup" aria-label="Pilihan jawaban">
              {q.options.map((o) => {
                const active = chosen === o.id;
                return (
                  <button key={o.id} role="radio" aria-checked={active} onClick={() => choose(o.id)} disabled={finishing}
                    className={clsx(
                      "flex w-full items-start gap-3 rounded-xl border-2 px-4 py-3 text-left transition",
                      active ? "border-royal bg-royal-50" : "border-slate-200 bg-white hover:border-royal/50 hover:bg-slate-50",
                    )}>
                    <span className={clsx("flex h-8 w-8 shrink-0 items-center justify-center rounded-lg text-sm font-bold",
                      active ? "bg-royal text-white" : "bg-slate-100 text-navy")}>{o.label}</span>
                    <span className="min-w-0 flex-1 pt-1 text-[15px] text-navy">
                      {o.option_text}
                      {o.image_url && <img src={o.image_url} alt={`Pilihan ${o.label}`} className="mt-2 max-h-40 rounded-lg border" />}
                    </span>
                  </button>
                );
              })}
            </div>
            {chosen && (
              <button onClick={clearAnswer} className="mt-3 text-xs font-semibold text-slate-500 hover:text-red-600">Batalkan jawaban soal ini</button>
            )}
          </div>

          <div className="mt-4 grid grid-cols-3 gap-2 sm:flex sm:justify-between">
            <Button variant="outline" icon={<ChevronLeft className="h-4 w-4" />} disabled={idx === 0} onClick={() => setIdx((i) => Math.max(0, i - 1))}>
              <span className="hidden sm:inline">Sebelumnya</span>
            </Button>
            <Button variant={doubtful ? "gold" : "outline"} className="whitespace-nowrap px-2 sm:px-4" icon={<Flag className="h-4 w-4" />} onClick={toggleDoubt}>
              Ragu-ragu
            </Button>
            {idx < questions.length - 1 ? (
              <Button onClick={() => setIdx((i) => Math.min(questions.length - 1, i + 1))}>
                <span className="hidden sm:inline">Selanjutnya</span> <ChevronRight className="h-4 w-4" />
              </Button>
            ) : (
              <Button variant="secondary" icon={<Send className="h-4 w-4" />} onClick={() => setConfirmOpen(true)}>Selesai</Button>
            )}
          </div>
          <div className="mt-3 flex gap-2 lg:hidden">
            <Button variant="outline" className="flex-1" icon={<Grid3x3 className="h-4 w-4" />} onClick={() => setNavOpen(true)}>
              Daftar soal ({stats.answered}/{questions.length})
            </Button>
            <Button variant="secondary" className="flex-1" icon={<Send className="h-4 w-4" />} onClick={() => setConfirmOpen(true)}>Selesai ujian</Button>
          </div>
          <p className="mt-3 hidden text-xs text-slate-400 lg:block">Pintasan: tombol A–E untuk memilih jawaban, panah kiri/kanan untuk berpindah soal.</p>
        </section>

        <aside className="hidden lg:block">
          <div className="sticky top-20 rounded-2xl border border-slate-200/70 bg-white p-4 shadow-soft">
            <h2 className="mb-3 font-bold text-navy">Navigasi soal</h2>
            <div className="max-h-[calc(100vh-260px)] overflow-y-auto pr-1">{navGrid}</div>
            <Button variant="secondary" className="mt-4 w-full" icon={<Send className="h-4 w-4" />} onClick={() => setConfirmOpen(true)}>
              Selesai ujian
            </Button>
          </div>
        </aside>
      </div>

      <Modal open={navOpen} onClose={() => setNavOpen(false)} title="Daftar soal" size="md">{navGrid}</Modal>

      <Modal open={confirmOpen || finishing || !!finishError} onClose={() => !finishing && (setConfirmOpen(false), setFinishError(null))} title="Akhiri ujian?" size="sm"
        footer={finishing ? undefined : <>
          <Button variant="outline" onClick={() => { setConfirmOpen(false); setFinishError(null); }}>Kembali mengerjakan</Button>
          <Button variant="secondary" onClick={finish}>Ya, akhiri ujian</Button>
        </>}>
        {finishing ? (
          <div className="flex flex-col items-center gap-3 py-6 text-center">
            <Loader2 className="h-8 w-8 animate-spin text-royal" />
            <p className="text-sm text-slate-600">Mengirim jawaban dan menghitung nilai…</p>
          </div>
        ) : (
          <div className="space-y-3 text-sm text-slate-600">
            {finishError && <Alert tone="error">{finishError}</Alert>}
            <p>Setelah diakhiri, jawaban tidak dapat diubah lagi.</p>
            <div className="grid grid-cols-3 gap-2 text-center text-xs">
              <div className="rounded-lg bg-emerald-50 p-2"><div className="text-lg font-bold text-emerald-700">{stats.answered}</div>Dijawab</div>
              <div className="rounded-lg bg-gold-50 p-2"><div className="text-lg font-bold text-gold-700">{stats.doubtful}</div>Ragu-ragu</div>
              <div className="rounded-lg bg-slate-100 p-2"><div className="text-lg font-bold text-slate-700">{stats.blank}</div>Belum</div>
            </div>
            {stats.blank > 0 && <p className="text-red-600">Masih ada {stats.blank} soal yang belum dijawab (bernilai 0).</p>}
            <p>Sisa waktu: <strong>{fmtClock(remaining)}</strong></p>
          </div>
        )}
      </Modal>
    </div>
  );
}
