# IndonesiaRoleplay

Gamemode roleplay berbasis open.mp dan Pawn. Repository ini dikembangkan pada branch `staging`; build CI hanya mengompilasi source dan menyimpan artifact untuk pemeriksaan. Workflow build tidak mengunggah file ke server.

## Status

- Source gamemode: fondasi pengembangan, belum siap produksi.
- Database: MySQL/MariaDB melalui BlueG MySQL R41-4.
- Password: BCrypt melalui samp-bcrypt 0.4.2.
- Server produksi: tetap menggunakan konfigurasi yang sudah aktif sampai seluruh tes staging dan persetujuan aktivasi selesai.

## Mulai

Baca [panduan setup](docs/SETUP.md), [rencana staging](docs/STAGING_PLAN.md), dan [catatan keputusan autentikasi/database](docs/AUTHENTICATION_DATABASE_DECISIONS.md).

Jangan commit `mysql.ini`, password database, token, atau kredensial SFTP. Gunakan `mysql.ini.example` sebagai template dan simpan file asli secara privat di root server.

## Build

Push perubahan ke branch `staging` untuk menjalankan GitHub Actions. Build yang sukses hanya membuktikan kompilasi Pawn dan verifikasi file AMX; build bukan bukti plugin dapat dimuat, database dapat diakses, atau gameplay berjalan.

## Keamanan dan deployment

Jangan gunakan gamemode ini pada server publik sebelum plugin Linux yang cocok, koneksi database terenkripsi, migrasi skema, dan seluruh tes autentikasi lulus pada server staging terisolasi. Deployment ke Lemehost merupakan langkah terpisah dan tidak dilakukan oleh workflow build staging.
