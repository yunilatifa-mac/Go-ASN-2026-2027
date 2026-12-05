import ReactMarkdown from "react-markdown";
import remarkGfm from "remark-gfm";
import clsx from "clsx";

/** Menampilkan teks soal/pembahasan (mendukung tebal, miring, daftar, tabel). */
export function Markdown({ children, className }: { children: string | null | undefined; className?: string }) {
  if (!children) return null;
  return (
    <div className={clsx("prose-goasn", className)}>
      <ReactMarkdown remarkPlugins={[remarkGfm]} components={{ a: (p) => <a {...p} target="_blank" rel="noreferrer" /> }}>
        {children}
      </ReactMarkdown>
    </div>
  );
}

/** Gambar soal dengan tampilan optimal (bisa diperbesar). */
export function QuestionImage({ src, alt }: { src: string | null | undefined; alt: string }) {
  if (!src) return null;
  return (
    <a href={src} target="_blank" rel="noreferrer" className="my-3 block" title="Buka gambar ukuran penuh">
      <img src={src} alt={alt} loading="lazy"
        className="mx-auto max-h-[460px] w-auto max-w-full rounded-xl border border-slate-200 bg-white object-contain" />
    </a>
  );
}
