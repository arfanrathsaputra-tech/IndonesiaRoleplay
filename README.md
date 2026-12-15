# IndonesiaRoleplay

Gamemode roleplay untuk open.mp yang dikembangkan dengan Pawn.

## Status saat ini

- Repository memiliki branch `main` dan `staging`.
- `staging` berisi implementasi pengembangan autentikasi BCrypt dan build CI. Build berhasil hanya membuktikan kompilasi; plugin native, koneksi database, autentikasi saat runtime, dan gameplay belum tervalidasi di server.
- `main` masih berisi scaffold autentikasi lama berbasis `SHA256_PassHash`; jangan gunakan untuk server publik.
- Workflow SFTP produksi dikunci dan tidak dapat mengunggah ke Lemehost sampai pengujian runtime terisolasi dan review keamanan selesai.
- Server GunGame lama tidak boleh diubah atau diganti tanpa persetujuan aktivasi terpisah.

## Workflow GitHub Actions

- [BR9LO read-only file inventory](.github/workflows/br9lo-readonly-check.yml): jalankan manual dari tab Actions untuk memeriksa metadata file/folder BR9LO serta membaca `server.cfg` secara terbatas. Hanya direktif non-rahasia dalam allowlist yang ditampilkan; password, pengaturan database, dan isi file lain tidak dicetak. Secret yang dibutuhkan: `BR9LO_CLIENT_API_KEY` (Client API key dengan izin baca server dan file). Workflow tidak menulis, menghapus, atau memindahkan file maupun mengubah server.
- [Build staging](.github/workflows/build-staging.yml): compile dan unggah artifact AMX untuk review, tanpa deployment.
- [SFTP production](.github/workflows/deploy-sftp.yml): safety-locked; tidak melakukan upload.
- [Validate BR9LO Termux helper](.github/workflows/validate-br9lo-termux.yml): memeriksa sintaks Bash, ShellCheck, dan output bantuan helper.

## Akses BR9LO melalui Termux

Helper tersedia di [tools/br9lo-termux.sh](tools/br9lo-termux.sh). Jalankan `termux-setup-storage` di Termux untuk izin penyimpanan Android, lalu `bash tools/br9lo-termux.sh setup`. Isi API key secara lokal di `~/.config/br9lo/termux.env`; jangan kirim token ke chat atau commit ke Git. Helper hanya menyediakan pemeriksaan identitas API, daftar direktori, dan upload dengan konfirmasi manual. Perintah baca/unduh isi file sengaja tidak disediakan agar helper tidak menjadi jalur pengambilan kredensial atau file privat. Upload hanya boleh dilakukan setelah backup dan persetujuan eksplisit. Helper tidak menghapus file, mengubah konfigurasi, mengimpor SQL, atau restart server.

- [Audit kompatibilitas host dan instance BR9LO](docs/BR9LO_HOST_COMPATIBILITY_AUDIT.md): membedakan dukungan open.mp pada tingkat provider dari runtime aktual server BR9LO yang sedang berjalan. Audit ini hanya riset; tidak mengubah server.

## Setup dan keselamatan

Baca [panduan setup dan rollout aman](docs/SETUP.md) sebelum mengubah dependensi, database, atau server. Jangan commit `mysql.ini`, token API, password database, atau kredensial SFTP. Simpan rahasia di GitHub Actions Secrets atau konfigurasi privat server yang sesuai.

Jangan mengaktifkan gamemode baru pada server produksi sebelum plugin Linux yang tepat, ABI open.mp, koneksi database/TLS, migrasi skema, dan alur registrasi/login diuji di instance staging terpisah.
