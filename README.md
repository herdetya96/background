# Deskboard — desktop produktif untuk Mac

Deskboard mengubah desktop MacBook-mu jadi papan produktivitas: **widget mengambang langsung di atas wallpaper**, ikon di menu bar untuk akses cepat, dan satu jendela berisi semua alat produktivitas.

| Fitur | Isi |
|---|---|
| 🖥️ **Widget di desktop** | Jam & tanggal, agenda, tugas, pomodoro, statistik fokus, sticky note, diary, dan bingkai foto. Tampil di atas wallpaper di semua Space. Bisa digeser, ditambah, atau dihapus (⌘⇧E untuk mode atur), dan bisa diletakkan di atas atau di belakang ikon Finder |
| 🍫 **Menu bar** | Timer pomodoro langsung di menu bar (`🎯 24:13`), tambah tugas cepat, agenda terdekat, dan tombol tampilkan/atur widget |
| ✅ **Tugas** | Filter Hari ini / Terjadwal / Semua / Selesai, prioritas, tenggat dengan jam, tambah cepat (Enter), pencarian, klik kanan untuk opsi, dan opsi kirim ke Google Calendar |
| 📅 **Kalender** | Grid bulanan dan agenda harian dalam dua kolom. Menampilkan acara dari semua kalender Google yang dicentang beserta tugas; bisa tambah dan hapus acara Google |
| 📔 **Diary** | Dua kolom (daftar dan editor), tersimpan otomatis. Ada mood harian, foto (bisa diseret masuk), pertanyaan pemantik, dan ringkasan mood 7 hari |
| 📝 **Sticky Notes** | Papan bertitik dengan catatan berwarna yang bisa diseret, dan bisa disematkan ke desktop serta widget |
| 🖼️ **Galeri** | Impor dari app Foto, dari file, atau dengan seret-lepas. Ada favorit, keterangan, dan bagikan, plus **jadikan wallpaper Mac** |
| ⏱️ **Pomodoro** | Fokus / istirahat / istirahat panjang, notifikasi dan suara, streak, grafik 7 hari, dan target harian. Tombol Spasi untuk mulai/jeda |
| 🌄 **Wallpaper Mac** | 8 gradien bawaan, foto sendiri, atau **wallpaper produktif** (kalender bulan ini, daftar tugas, dan kutipan) yang langsung dipasang ke semua layar |
| 🧩 **Widget macOS** | Tugas (bisa dicentang langsung), Agenda, Pomodoro (tombol mulai/jeda), Sticky Note, dan Produktivitas. Bisa ditaruh di Notification Center atau desktop (Sonoma) |
| 🗣️ **Siri / Shortcuts** | "Mulai fokus di Deskboard", "Tambah tugas di Deskboard" |

## Teknologi

- **SwiftUI + SwiftData**, macOS 14 Sonoma ke atas. Semua data tersimpan lokal di Mac.
- **AppKit** untuk jendela transparan di level desktop (`NSWindow` di atas wallpaper, ikut semua Space) dan blur asli macOS.
- **MenuBarExtra**, jendela **Settings** (⌘,), dan opsi buka otomatis saat login (`SMAppService`).
- **WidgetKit + App Intents** untuk widget interaktif.
- **App Group** untuk berbagi data antara app dan widget.
- **Google Sign-In + Google Calendar API v3**.
- **XcodeGen** untuk membuat `.xcodeproj` dari `project.yml`.

## Struktur folder

```
project.yml                 Spesifikasi project (XcodeGen)
Config/Deskboard.xcconfig   Bundle ID, Team, App Group, Google Client ID
Shared/                     Dipakai app + widget: model SwiftData, logika pomodoro, cache event, App Intents
Deskboard/                  App macOS
  App/                      Entry point (jendela, menu bar, Settings), state, sidebar
  Desktop/                  Jendela lapisan desktop, widget yang bisa digeser, halaman Desktop & Wallpaper
  MenuBar/                  Panel menu bar
  Todo/ Calendar/ Diary/ Notes/ Gallery/ Pomodoro/ Settings/
  Support/                  Gaya kartu kaca, util gambar, pemasang wallpaper
DeskboardWidgets/           Widget extension macOS
```

## Unduh DMG (tanpa Xcode)

Setiap push, GitHub Actions mem-build app di runner macOS lalu membuat `Deskboard-<versi>.dmg`:

1. Buka tab **Actions** di repo → workflow **Build DMG** → run terbaru yang hijau.
2. Di bagian **Artifacts**, unduh **Deskboard-dmg** (berupa .zip berisi .dmg).
3. Buka DMG-nya, lalu seret **Deskboard** ke **Applications**.
4. Karena build ini tidak ditandatangani Apple Developer ID, macOS akan memblokirnya saat pertama dibuka. Buka **Pengaturan Sistem → Privasi & Keamanan → "Tetap Buka"**, atau jalankan:

   ```bash
   xattr -dr com.apple.quarantine /Applications/Deskboard.app
   ```

Workflow juga bisa dijalankan manual (tombol **Run workflow**). Push tag `v*` (mis. `v1.0.0`) untuk sekalian membuat **GitHub Release** berisi DMG.

> **Batasan DMG dari CI:** build ini ad-hoc (tanpa Team), jadi entitlement Keychain Sharing dilepas. Akibatnya **login Google kemungkinan tidak bisa tersimpan**, dan **widget macOS (Notification Center) bisa tidak muncul**. Widget desktop, menu bar, tugas, diary, sticky notes, galeri, pomodoro, dan wallpaper tetap jalan. Untuk semua fitur, build sendiri dengan Team-mu (lihat bawah).

## Build DMG sendiri (semua fitur)

Setelah langkah "Cara menjalankan" no. 1–2 di bawah (XcodeGen terpasang dan Team terisi):

```bash
./scripts/build-dmg.sh
```

Hasilnya `build/Deskboard-<versi>.dmg`, ditandatangani dengan Team-mu. Untuk dibagikan ke orang lain tanpa peringatan Gatekeeper (butuh Apple Developer Program berbayar):

```bash
NOTARY_PROFILE=nama-profil ./scripts/build-dmg.sh developer-id
```

`nama-profil` dibuat sekali dengan `xcrun notarytool store-credentials`.

## Cara menjalankan

Butuh Mac dengan **macOS 14 dan Xcode 15 atau lebih baru**.

1. Pasang XcodeGen (sekali saja):

   ```bash
   brew install xcodegen
   ```

2. Buka `Config/Deskboard.xcconfig`, lalu ubah `BUNDLE_ID_PREFIX` ke milikmu (mis. `com.namakamu`). Isi juga `DEVELOPMENT_TEAM` dengan Team ID-mu. Nilai pribadi bisa ditaruh di `Config/Local.xcconfig`, yang sudah di-ignore git.

3. Generate project lalu buka di Xcode:

   ```bash
   xcodegen generate
   ```

   ```bash
   open Deskboard.xcodeproj
   ```

4. Di Xcode, cek *Signing & Capabilities* untuk target **Deskboard** dan **DeskboardWidgets**: Team harus terpilih. Capability App Groups dan Keychain Sharing sudah otomatis dari entitlements.

5. Jalankan dengan ⌘R. Widget langsung muncul di desktop, dan ikon Deskboard muncul di menu bar.

> **Team wajib diisi.** Entitlement Keychain Sharing (untuk login Google) dan widget WidgetKit butuh app yang ditandatangani dengan Team; tanpa Team, app bisa gagal dibuka. Widget di Notification Center / desktop Sonoma hanya muncul kalau app ditandatangani dengan Team. Kalau widget belum muncul, jalankan app sekali dari folder Applications.

### Pintasan keyboard

| Pintasan | Aksi |
|---|---|
| ⌘⇧D | Tampilkan / sembunyikan widget desktop |
| ⌘⇧E | Masuk / keluar mode atur tata letak widget |
| ⌘⇧P | Mulai / jeda pomodoro |
| ⌘N | Item baru (tugas, catatan diary, sticky note) |
| ⌘, | Pengaturan |

## Google Calendar

1. Buka [Google Cloud Console](https://console.cloud.google.com/), buat project, lalu aktifkan **Google Calendar API**.
2. Atur **OAuth consent screen** (tipe *External*). Tambahkan scope `.../auth/calendar.readonly` dan `.../auth/calendar.events`, lalu masukkan email Google-mu sebagai *Test user*.
3. Buat **Credentials → OAuth client ID → iOS**. Tipe iOS juga dipakai untuk app macOS. Isi Bundle ID yang sama dengan app (mis. `com.namakamu.deskboard`).
4. Salin **Client ID** dan **iOS URL scheme** (reversed client ID) ke `Config/Deskboard.xcconfig` atau `Local.xcconfig`:

   ```
   GOOGLE_CLIENT_ID = 1234567890-abc.apps.googleusercontent.com
   GOOGLE_REVERSED_CLIENT_ID = com.googleusercontent.apps.1234567890-abc
   ```

5. Jalankan `xcodegen generate` lagi, build, lalu buka **Pengaturan (⌘,) → Google → Masuk dengan Google**.

Acara 14 hari ke depan disimpan di cache App Group, jadi widget desktop dan widget macOS tetap menampilkan jadwal tanpa membuka jendela utama.

## Ide pengembangan berikutnya

- Sinkronisasi iCloud (CloudKit) antar Mac
- Tugas berulang dan pengingat per tugas
- Widget desktop per layar (multi-monitor dengan tata letak berbeda)
- Tema warna widget desktop (terang / gelap / mengikuti wallpaper)
