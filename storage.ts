import { supabase } from "./supabase";

const BUCKET = "question-images";
const MAX = 5 * 1024 * 1024;
const TYPES = ["image/png", "image/jpeg", "image/webp", "image/svg+xml", "image/gif"];

/** Mengunggah gambar soal ke Supabase Storage dan mengembalikan URL publik. */
export async function uploadQuestionImage(file: File, folder: string): Promise<string> {
  if (!TYPES.includes(file.type)) throw new Error("Format gambar harus PNG, JPG, WEBP, SVG, atau GIF.");
  if (file.size > MAX) throw new Error("Ukuran gambar maksimal 5 MB.");
  const ext = file.name.split(".").pop()?.toLowerCase() || "png";
  const path = `${folder}/${crypto.randomUUID()}.${ext}`;
  const { error } = await supabase.storage.from(BUCKET).upload(path, file, { cacheControl: "31536000", upsert: false, contentType: file.type });
  if (error) throw error;
  return supabase.storage.from(BUCKET).getPublicUrl(path).data.publicUrl;
}
