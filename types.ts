export type AppRole = "super_admin" | "guru" | "peserta";
export type NeedType = "umum" | "cum_laude" | "diaspora" | "disabilitas" | "papua" | "olahragawan";
export type ExamKind = "SKD" | "SKB";
export type PackageMode = "simulasi" | "latihan";
export type Subtest = "TWK" | "TIU" | "TKP" | "SKB";
export type Difficulty = "mudah" | "sedang" | "sulit";

export interface Account {
  user_id: string;
  role: AppRole | null;
  raw_role: AppRole | null;
  full_name: string | null;
  teacher_id: string | null;
  student: {
    id: string;
    participant_number: string | null;
    study_group: string | null;
    is_netra: boolean;
    is_kdkmp_knmp: boolean;
    tpk_score: number | null;
    teacher_name: string | null;
  } | null;
}

export interface ExamCategory {
  id: string;
  code: string;
  name: string;
  exam_kind: ExamKind;
  description: string | null;
  sort_order: number;
}

export interface ExamPackage {
  id: string;
  title: string;
  description: string | null;
  exam_kind: ExamKind;
  category_id: string | null;
  mode: PackageMode;
  need_type: NeedType;
  duration_minutes: number;
  duration_netra_minutes: number | null;
  skb_question_count: 80 | 100 | null;
  apply_tpk_bonus: boolean;
  shuffle_questions: boolean;
  show_review: boolean;
  is_published: boolean;
  created_at: string;
}

export interface StudentPackage {
  id: string;
  title: string;
  description: string | null;
  exam_kind: ExamKind;
  mode: PackageMode;
  need_type: NeedType;
  category: string | null;
  category_code: string | null;
  question_count: number;
  subtests: Subtest[];
  duration_minutes: number;
  skb_question_count: number | null;
  attempts: number;
  best_score: number | null;
  max_score: number | null;
  running_session_id: string | null;
}

export interface QuestionBank {
  id: string;
  name: string;
  exam_kind: ExamKind;
  category_id: string | null;
  description: string | null;
  created_at: string;
}

export interface AnswerOption {
  id?: string;
  question_id?: string;
  label: string;
  option_text: string;
  image_url: string | null;
  weight: number;
}

export interface Question {
  id: string;
  code: string;
  bank_id: string;
  subtest: Subtest;
  materi: string;
  submateri: string;
  difficulty: Difficulty;
  question_text: string;
  image_url: string | null;
  created_at: string;
  updated_at: string;
}

export interface CompetencyItem {
  subtest: Subtest;
  materi: string;
  score: number;
  max: number;
  questions: number;
  answered: number;
  correct: number;
}

export interface PassItem {
  key: string;
  label: string;
  required: number | null;
  value: number;
  ok: boolean;
}

export interface PassDetail {
  passed: boolean | null;
  label?: string;
  rule?: string;
  items?: PassItem[];
  total?: number;
  note?: string;
  regulation_ref?: string;
  tpk_bonus?: { applied: boolean; bonus: number; tpk_score: number | null; tpk_min: number | null };
}

export interface ExamResult {
  id: string;
  session_id: string;
  student_id: string;
  package_id: string;
  exam_kind: ExamKind;
  mode: PackageMode;
  need_type: NeedType;
  score_twk: number | null;
  score_tiu: number | null;
  score_tkp: number | null;
  score_skb_raw: number | null;
  score_skb_bonus: number | null;
  total_score: number;
  max_score: number;
  question_count: number;
  answered_count: number;
  blank_count: number;
  passed: boolean | null;
  pass_detail: PassDetail;
  competency: CompetencyItem[];
  finished_at: string;
}

export interface PassingGrade {
  need_type: NeedType;
  label: string;
  rule: "per_subtest" | "total_and_tiu" | "lowest_applicant";
  twk_min: number | null;
  tiu_min: number | null;
  tkp_min: number | null;
  total_min: number | null;
  description: string | null;
  regulation_ref: string;
}

export interface ScoreSetting {
  subtest: Subtest;
  question_count: number | null;
  correct_weight: number;
  wrong_weight: number;
  blank_weight: number;
  min_option_weight: number;
  max_option_weight: number;
  max_score: number | null;
  regulation_ref: string;
}

export interface ExamRule {
  exam_kind: ExamKind;
  duration_minutes: number;
  duration_netra_minutes: number;
  tpk_min_score: number | null;
  tpk_bonus_percent: number | null;
  regulation_ref: string;
}

export interface LeaderboardRow {
  rank: number;
  student_id: string;
  full_name: string;
  study_group: string | null;
  best_total: number;
  score_twk: number;
  score_tiu: number;
  score_tkp: number;
  attempts: number;
  best_at: string;
  is_me: boolean;
}

export interface SessionQuestion {
  id: string;
  number: number;
  subtest: Subtest;
  question_text: string;
  image_url: string | null;
  options: { id: string; label: string; option_text: string; image_url: string | null }[];
}

export interface SessionData {
  session: {
    id: string;
    status: "berlangsung" | "selesai";
    started_at: string;
    deadline_at: string;
    server_now: string;
    duration_minutes: number;
    need_type: NeedType;
  };
  package: { id: string; title: string; exam_kind: ExamKind; mode: PackageMode };
  participant: { full_name: string; participant_number: string | null };
  questions: SessionQuestion[];
  answers: { question_id: string; option_id: string | null; is_doubtful: boolean }[];
  result_id: string | null;
}

export interface ReviewQuestion {
  number: number;
  id: string;
  code: string;
  subtest: Subtest;
  materi: string;
  submateri: string;
  question_text: string;
  image_url: string | null;
  chosen_option_id: string | null;
  is_doubtful: boolean;
  options: { id: string; label: string; option_text: string; image_url: string | null; weight: number }[];
  explanation: string | null;
  explanation_image_url: string | null;
}

export interface ResultReview {
  result: ExamResult;
  package: { id: string; title: string; exam_kind: ExamKind; mode: PackageMode; need_type: NeedType; show_review: boolean };
  session: { started_at: string; finished_at: string; finish_reason: string | null; duration_minutes: number };
  participant: { full_name: string; participant_number: string | null; study_group: string | null };
  passing: PassingGrade[];
  review: ReviewQuestion[] | null;
}
