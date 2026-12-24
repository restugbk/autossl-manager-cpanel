<h1 align="center">🔐 AutoSSL Manager</h1>

<p align="center">
  <b>Kelola AutoSSL per akun cPanel &amp; WHM lewat menu interaktif.</b><br>
  Pilih nomor menu, masukkan username cPanel, lalu cek hasilnya di terminal.
</p>

<p align="center">
  <img alt="Bash" src="https://img.shields.io/badge/shell-Bash-121011?logo=gnu-bash&amp;logoColor=white">
  <img alt="Linux" src="https://img.shields.io/badge/platform-Linux-informational?logo=linux&amp;logoColor=white">
  <img alt="cPanel dan WHM" src="https://img.shields.io/badge/cPanel-WHM-FF6C2C?logo=cpanel&amp;logoColor=white">
  <img alt="Powered by RESTUGBK" src="https://img.shields.io/badge/POWERED%20BY-RESTUGBK-ff2d95">
</p>

---

## ✨ Fitur

- **Satu skrip Bash** untuk mengelola AutoSSL dari WHM Terminal atau SSH.
- **Cukup pakai username** untuk menyertakan kembali semua domain satu akun dan menjalankan AutoSSL.
- **Cek tanpa perubahan** untuk melihat daftar domain, pengecualian, dan masalah yang dicatat cPanel.
- **Pilih per domain** dengan memasukkan nomor, misalnya `1,3`. Domain lain tetap mengikuti pengaturan sebelumnya.
- **Cadangan otomatis** sebelum daftar pengecualian berubah. Pulihkan lewat menu kapan pun dibutuhkan.
- **Verifikasi perubahan** dengan membaca ulang hasil dari UAPI sebelum melanjutkan.

## 🐧 Kebutuhan server

| Komponen | Keterangan |
|---|---|
| Server | Linux dengan cPanel & WHM, UAPI, dan `autossl_check` |
| Akses | `root` lewat WHM Terminal atau SSH dengan `sudo` |
| Terminal | Bash 4.4 atau lebih baru dengan `awk` dan `jq` 1.6 atau lebih baru |
| AutoSSL | Provider aktif di **WHM → SSL/TLS → Manage AutoSSL** dan fitur AutoSSL aktif untuk akun tujuan |

Kalau `jq` belum tersedia, pilih perintah yang sesuai dengan server.

| Sistem | Perintah sebagai root |
|---|---|
| AlmaLinux, Rocky Linux, CloudLinux dengan DNF | `dnf install jq` |
| Ubuntu | `apt update && apt install jq` |

## 🚀 Cara pakai

Jalankan dari **WHM → Server Configuration → Terminal** sebagai root. Untuk pemakaian pertama, lihat isi [skrip](./autossl-manager.sh) sebelum menjalankannya. Perintah `curl` dan `wget` mengambil versi terbaru dari branch `main`.

**Sekali jalan dengan curl**

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/restugbk/autossl-manager-cpanel/main/autossl-manager.sh)
```

Kalau sudah yakin ingin menyertakan **semua domain dalam satu akun**, tambahkan `--aktif` agar langsung diminta username tanpa membuka menu.

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/restugbk/autossl-manager-cpanel/main/autossl-manager.sh) --aktif
```

**Sekali jalan dengan wget**

```bash
bash <(wget -qO- https://raw.githubusercontent.com/restugbk/autossl-manager-cpanel/main/autossl-manager.sh)
```

**Simpan di server untuk dipakai berulang kali**

```bash
git clone https://github.com/restugbk/autossl-manager
cd autossl-manager
sudo bash autossl-manager.sh
```

Kalau sudah login sebagai root, cukup jalankan `bash autossl-manager.sh`.

## 📋 Menu

```text
── AUTOSSL ─────────────────────────────────────
[1]  Sertakan semua domain + jalankan AutoSSL
[2]  Jalankan AutoSSL dengan pengecualian saat ini
[3]  Cek domain, pengecualian dan masalah
── DOMAIN ──────────────────────────────────────
[4]  Sertakan domain pilihan
[5]  Kecualikan domain pilihan
── CADANGAN ────────────────────────────────────
[6]  Simpan daftar pengecualian
[7]  Pulihkan daftar pengecualian
[0]  Keluar
```

**Kalau log menampilkan `COMPLETELY_EXCLUDED`**, mulai dari menu **3**. Pilih **1** kalau semua domain akun memang perlu dikelola AutoSSL. Skrip akan menampilkan nama yang dikecualikan dan meminta konfirmasi sebelum mengubahnya.

Kalau hanya satu website yang perlu diaktifkan, pilih **4**, masukkan nomor domainnya, lalu pakai **2** untuk menjalankan AutoSSL. Menu **4** dan **5** hanya memperbarui daftar. Menu **5** menawarkan nama yang dilaporkan oleh `DomainInfo list_domains`.

## ⚡ Mode cepat

Contoh di bawah dijalankan dari folder repo sebagai root. Ganti `demouser` dengan **username cPanel**, misalnya nama yang muncul di **WHM → List Accounts**.

| Tujuan | Perintah |
|---|---|
| Lihat pengecualian dan masalah | `bash autossl-manager.sh --cek demouser` |
| Jalankan AutoSSL dengan daftar saat ini | `bash autossl-manager.sh --run demouser` |
| Minta username lewat prompt, lalu sertakan semua domain dan jalankan | `bash autossl-manager.sh --aktif` |
| Langsung sertakan semua domain dan jalankan | `bash autossl-manager.sh demouser` |
| Lihat bantuan | `bash autossl-manager.sh --help` |

> [!WARNING]
> Mode `--aktif` dan pemanggilan langsung dengan username menghapus **semua pengecualian pada satu akun** tanpa pertanyaan tambahan. Termasuk domain yang sengaja dikecualikan. Kalau ada SSL berbayar atau layanan eksternal, cek dulu lewat `--cek` dan gunakan menu **4** untuk memilih domain.

## 💾 Cadangan dan pemulihan

- Cadangan JSON disimpan di `/root/.autossl-manager/<username>/` dengan izin file `600`. Nama file memakai waktu UTC.
- Menu **7** menampilkan cadangan milik akun yang dipilih. Cocokkan daftar lama dan daftar baru sebelum menyetujui pemulihan.
- Saat daftar berubah, skrip menyimpan daftar sebelumnya. Kalau penyimpanan gagal, skrip membatalkan perubahan.
- Cadangan hanya berisi daftar pengecualian dan identitas akun. Pemulihan tidak mengembalikan sertifikat atau private key.

## 📝 Catatan

- Skrip bekerja pada **satu akun per operasi**. Pengaturan provider, paket hosting, dan jadwal server tetap mengikuti WHM.
- cPanel menjalankan pemeriksaan AutoSSL secara berkala. Tidak perlu membuat cron tambahan untuk skrip ini.
- `--run` dapat meminta dan memasang sertifikat sesuai kebijakan WHM. Untuk pemeriksaan tanpa perubahan, gunakan `--cek`.
- Jika penerbitan tertunda atau gagal, lihat **WHM → SSL/TLS → Manage AutoSSL → Logs**. Periksa DNS dan hasil validasi domain (DCV). Perubahan pengecualian tetap tersimpan meski penerbitan gagal.
- `TLS Status: OK` menunjukkan kondisi sertifikat pada server. Buka website lewat HTTPS untuk memeriksa aplikasi dan koneksi publik secara terpisah.
- Dalam mode perintah langsung, kode keluar `0` berarti perintah selesai, `1` berarti terjadi kesalahan, dan `2` berarti UAPI mencatat masalah atau log memuat `COMPLETELY_EXCLUDED` untuk setidaknya satu website. Kode `0` tidak menjamin semua website bisa diakses.

## 🔎 Membaca hasil di v1.0.1

Jika log berisi `COMPLETELY_EXCLUDED`, AutoSSL melewati website tersebut walaupun ringkasan cPanel menyebut cakupan optimal. Menu **2** mempertahankan daftar pengecualian. Lihat **3** untuk memeriksa nama yang dikecualikan. Biarkan pengecualian yang memang disengaja.

Daftar masalah UAPI yang kosong ditampilkan sebagai informasi. Untuk memastikan penerbitan, lihat hasil pemasangan pada setiap website dan periksa sertifikat yang disajikan lewat HTTPS.

## 📚 Referensi

- [Manage AutoSSL di WHM](https://docs.cpanel.net/whm/ssl-tls/manage-autossl/)
- [Cara menyertakan atau mengecualikan domain](https://support.cpanel.net/hc/en-us/articles/35810307713303-How-can-I-include-and-exclude-domains-for-AutoSSL)
- [Dokumentasi autossl_check](https://docs.cpanel.net/whm/scripts/the-autossl_check-script/)
- [cPanel UAPI untuk AutoSSL](https://api.docs.cpanel.net/specifications/cpanel.openapi/auto-generated-ssl-certificates)

---

<p align="center">
  <sub>Made with ☕ by <a href="https://github.com/restugbk">RESTUGBK</a></sub>
</p>
