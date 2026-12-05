import { supabase } from "@/lib/supabase";
import type { ExamResult } from "@/lib/types";
import { unwrap } from "@/lib/useAsync";

export interface GuruStudent {
  id: string;
  participant_number: string | null;
  study_group: string | null;
  profiles: { full_name: string } | null;
}
export type GuruResult = ExamResult & { exam_packages: { title: string } | null };

export interface StudentSummary extends GuruStudent {
  name: string;
  results: GuruResult[];
  skdCount: number;
  best: number | null;
  last: GuruResult | null;
}

/** Memuat peserta bimbingan beserta hasil ujiannya (RLS membatasi ke peserta milik guru). */
export async function loadGuruData(teacherId: string) {
  const [students, results] = await Promise.all([
    supabase.from("students").select("id, participant_number, study_group, profiles(full_name)").eq("teacher_id", teacherId).then(unwrap),
    supabase.from("exam_results").select("*, exam_packages(title)").order("finished_at", { ascending: true }).then(unwrap),
  ]);
  const byStudent = new Map<string, GuruResult[]>();
  for (const r of results as GuruResult[]) {
    const arr = byStudent.get(r.student_id) ?? [];
    arr.push(r);
    byStudent.set(r.student_id, arr);
  }
  const summaries: StudentSummary[] = (students as unknown as GuruStudent[]).map((s) => {
    const rs = byStudent.get(s.id) ?? [];
    const skd = rs.filter((r) => r.exam_kind === "SKD" && r.mode === "simulasi");
    return {
      ...s,
      name: s.profiles?.full_name ?? "–",
      results: rs,
      skdCount: skd.length,
      best: skd.length ? Math.max(...skd.map((r) => r.total_score)) : null,
      last: skd[skd.length - 1] ?? null,
    };
  }).sort((a, b) => a.name.localeCompare(b.name));
  return { students: summaries, results: results as GuruResult[] };
}
