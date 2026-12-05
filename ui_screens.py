"""Uji tampilan: menjalankan alur peserta, admin, dan guru lalu menyimpan tangkapan layar."""
import sys
from playwright.sync_api import sync_playwright

BASE = "http://localhost:5173"
OUT = sys.argv[1] if len(sys.argv) > 1 else "/tmp/shots"
errors = []


def shot(page, name, full=False):
    page.wait_for_timeout(1600)
    page.screenshot(path=f"{OUT}/{name}.png", full_page=full)
    print("shot", name)


with sync_playwright() as p:
    browser = p.chromium.launch(executable_path="/usr/bin/google-chrome", args=["--no-sandbox"])
    ctx = browser.new_context(viewport={"width": 1366, "height": 860}, locale="id-ID")
    page = ctx.new_page()
    page.on("console", lambda m: errors.append(f"{m.type}: {m.text}") if m.type == "error" else None)
    page.on("pageerror", lambda e: errors.append(f"pageerror: {e}"))

    # ---------- Peserta ----------
    page.goto(BASE + "/masuk")
    page.wait_for_selector("text=Masuk ke GO ASN 2026")
    shot(page, "01_login")
    page.fill("input[autocomplete=name]", "Budi Santoso")
    page.fill("input[autocomplete=one-time-code]", "budi2026cd")
    page.click("button[type=submit]")
    page.wait_for_url("**/peserta")
    page.wait_for_selector("text=Total simulasi")
    shot(page, "02_peserta_dashboard", full=True)

    page.goto(BASE + "/peserta/paket")
    page.wait_for_selector("text=Simulasi SKD CPNS 2026 – Paket 1")
    shot(page, "03_peserta_paket")
    card = page.locator("div.rounded-2xl", has_text="Simulasi SKD CPNS 2026 – Paket 1").last
    card.get_by_role("button").click()
    page.get_by_role("button", name="Mulai sekarang").click()
    page.wait_for_url("**/ujian/**")
    page.wait_for_selector("text=Navigasi soal")
    page.locator("[role=radio]").nth(1).click()
    page.wait_for_timeout(800)
    shot(page, "04_ujian_twk")
    # menuju soal figural pertama (TIU bergambar)
    for i in range(30, 66):
        page.locator("aside button", has_text=str(i)).first.click()
        page.wait_for_timeout(120)
        if page.locator("section img").count() > 0:
            break
    page.locator("[role=radio]").first.click()
    page.get_by_role("button", name="Ragu-ragu").click()
    page.wait_for_timeout(900)
    shot(page, "05_ujian_figural")
    # jawab 40 soal pertama untuk hasil yang lebih bermakna
    for i in range(1, 41):
        page.locator("aside button", has_text=str(i)).first.click()
        page.locator("[role=radio]").nth(i % 5).click()
    page.wait_for_timeout(1200)
    shot(page, "06_ujian_navigasi")

    mob = ctx.new_page()
    mob.set_viewport_size({"width": 390, "height": 844})
    mob.goto(page.url)
    mob.wait_for_selector("text=Soal 1")
    shot(mob, "07_ujian_mobile")
    mob.close()

    page.locator("aside").get_by_role("button", name="Selesai ujian").click()
    page.wait_for_selector("text=Akhiri ujian?")
    shot(page, "08_konfirmasi_selesai")
    page.get_by_role("button", name="Ya, akhiri ujian").click()
    page.wait_for_url("**/peserta/hasil/**")
    page.wait_for_selector("text=Pembahasan soal")
    shot(page, "09_hasil", full=True)

    page.goto(BASE + "/peserta/ranking")
    page.wait_for_selector("text=Ranking Peserta")
    shot(page, "10_ranking")
    page.goto(BASE + "/peserta")
    page.wait_for_selector("text=Grafik perkembangan SKD")
    shot(page, "11_peserta_dashboard_after", full=True)
    page.get_by_role("button", name="Keluar").first.click()
    page.wait_for_url("**/masuk")

    # ---------- Admin ----------
    page.get_by_role("button", name="Admin / Guru").click()
    page.fill("input[type=email]", "admin@uji.id")
    page.fill("input[type=password]", "password12")
    page.click("button[type=submit]")
    page.wait_for_url("**/admin")
    page.wait_for_selector("text=Rata-rata SKD")
    shot(page, "12_admin_dashboard", full=True)
    for path, wait, name in [
        ("/admin/pengguna", "Kode akses", "13_admin_pengguna"),
        ("/admin/paket", "Simulasi SKD CPNS 2026", "14_admin_paket"),
        ("/admin/bank-soal", "Bank Soal SKD 2026", "15_admin_bank_soal"),
        ("/admin/pengaturan", "KepmenPANRB Nomor 674", "17_admin_pengaturan"),
        ("/admin/hasil", "Hasil & Laporan", "18_admin_hasil"),
        ("/admin/impor", "Impor Soal Massal", "19_admin_impor"),
    ]:
        page.goto(BASE + path)
        page.wait_for_selector(f"text={wait}")
        shot(page, name)
    page.goto(BASE + "/admin/paket")
    page.get_by_role("link", name="Simulasi SKD CPNS 2026 – Paket 1").click()
    page.wait_for_selector("text=Soal dalam paket")
    shot(page, "16_admin_paket_editor")
    page.goto(BASE + "/admin/bank-soal")
    page.fill("input[placeholder^='Cari kode']", "TIU-0031")
    page.wait_for_timeout(900)
    page.locator("table a").first.click()
    page.wait_for_selector("text=Pilihan jawaban")
    page.get_by_role("button", name="Pratinjau").click()
    shot(page, "20_admin_editor_soal", full=True)
    page.goto(BASE + "/admin/pengaturan")
    page.get_by_role("button", name="Passing grade").click()
    shot(page, "21_admin_passing")
    page.get_by_role("button", name="Keluar").first.click()
    page.wait_for_url("**/masuk")

    # ---------- Guru ----------
    page.get_by_role("button", name="Admin / Guru").click()
    page.fill("input[type=email]", "guru2@uji.id")
    page.fill("input[type=password]", "password12")
    page.click("button[type=submit]")
    page.wait_for_url("**/guru")
    page.wait_for_selector("text=Peserta bimbingan")
    shot(page, "22_guru_dashboard", full=True)
    page.goto(BASE + "/guru/peserta")
    page.get_by_role("link", name="Analisis").first.click()
    page.wait_for_selector("text=Riwayat simulasi")
    shot(page, "23_guru_detail_peserta", full=True)

    browser.close()

print("\nKONSOL ERROR:" if errors else "\nTidak ada error konsol.")
for e in errors:
    print(" ", e[:300])
