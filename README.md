# Deskboard — desktop produktivitas di iPhone

Deskboard mengubah layar app jadi **"desktop" pribadi**: wallpaper pilihanmu, jam besar, widget yang bisa digeser bebas, dan dock berisi semua alat produktivitas.

| Fitur | Isi |
|---|---|
| 🖥️ **Desktop** | Wallpaper (gradien bawaan / foto sendiri), jam & sapaan, widget yang bisa digeser, ditambah, dan dihapus (tombol **Atur**), dock di bawah |
| ✅ **Tugas** | Filter Hari ini / Terjadwal / Semua / Selesai, prioritas, tenggat + jam, tambah cepat, swipe untuk selesai/hapus, opsi kirim ke Google Calendar |
| 📅 **Kalender** | Grid bulanan (Senin di awal), titik merah = acara Google, titik hijau = tugas; detail acara, tambah & hapus acara Google, semua kalender yang dicentang di Google ikut tampil |
| 📔 **Diary** | Mood harian, foto, pertanyaan pemantik, pencarian, ringkasan mood 7 hari |
| 📝 **Sticky Notes** | Papan bertitik, catatan berwarna bisa digeser, sematkan ke desktop & widget |
| 🖼️ **Galeri** | Impor banyak foto, favorit, keterangan, bagikan, jadikan wallpaper desktop |
| ⏱️ **Pomodoro** | Fokus / istirahat / istirahat panjang, notifikasi, Live Activity (Lock Screen & Dynamic Island), streak, grafik 7 hari, target harian |
| 📱 **Widget iOS** | Tugas (bisa dicentang langsung), Agenda, Pomodoro (tombol mulai/jeda), Sticky Note, Produktivitas — Home Screen & Lock Screen |
| 🪄 **Wallpaper iPhone** | Buat gambar wallpaper berisi kalender bulan ini + tugas, simpan ke Foto, pasang sebagai Lock Screen |
| 🗣️ **Siri / Shortcuts** | "Mulai fokus di Deskboard", "Tambah tugas di Deskboard" |

## Teknologi

- **SwiftUI** + **SwiftData** (iOS 17+), semua data tersimpan lokal di perangkat
- **WidgetKit** + **App Intents** (widget interaktif) + **ActivityKit** (Live Activity)
- **App Group** untuk berbagi data antara app dan widget
- **Google Sign-In + Google Calendar API v3** untuk integrasi kalender
- **XcodeGen** untuk membuat file `.xcodeproj` dari `project.yml`

## Struktur folder

```
project.yml                 Spesifikasi project (XcodeGen)
Config/Deskboard.xcconfig   Bundle ID, Team, App Group, Google Client ID
Shared/                     Dipakai app + widget: model SwiftData, logika pomodoro, cache event, App Intents
Deskboard/                  App utama
  App/                      Entry point, router, root view
  Desktop/                  Desktop, widget yang bisa digeser, dock, pembuat wallpaper iPhone
  Todo/ Calendar/ Diary/ Notes/ Gallery/ Pomodoro/ Settings/
  Support/                  Gaya kartu kaca, util gambar, pengelola wallpaper
DeskboardWidgets/           Widget extension + Live Activity
```

## Cara menjalankan

Butuh Mac dengan **Xcode 15 atau lebih baru**.

1. Pasang XcodeGen (sekali saja):

   ```bash
   brew install xcodegen
   ```

2. Buka `Config/Deskboard.xcconfig`, lalu ubah `BUNDLE_ID_PREFIX` ke milikmu (mis. `com.namakamu`). Kalau mau, isi `DEVELOPMENT_TEAM` juga. Nilai pribadi bisa ditaruh di `Config/Local.xcconfig` (sudah di-ignore git) supaya tidak ikut ter-commit.

3. Generate project lalu buka di Xcode:

   ```bash
   xcodegen generate
   ```

   ```bash
   open Deskboard.xcodeproj
   ```

4. Di Xcode, pilih target **Deskboard** → *Signing & Capabilities* → pilih Team. Lakukan hal yang sama untuk target **DeskboardWidgets**. Pastikan capability **App Groups** di kedua target berisi `group.<BUNDLE_ID_PREFIX>.deskboard` (sudah otomatis dari entitlements).

5. Jalankan di iPhone atau simulator (⌘R).

> Tanpa App Group yang valid (mis. belum ada Team), app tetap jalan dengan penyimpanan lokal, tapi widget tidak bisa membaca datanya.

## Google Calendar

1. Buka [Google Cloud Console](https://console.cloud.google.com/), buat project, lalu aktifkan **Google Calendar API**.
2. Atur **OAuth consent screen** (tipe *External*). Tambahkan scope `.../auth/calendar.readonly` dan `.../auth/calendar.events`, lalu masukkan email Google-mu sebagai *Test user* selama app masih tahap testing.
3. Buat **Credentials → OAuth client ID → iOS**, lalu isi Bundle ID yang sama dengan app (mis. `com.namakamu.deskboard`).
4. Salin **Client ID** dan **iOS URL scheme** (reversed client ID) ke `Config/Deskboard.xcconfig` (atau `Local.xcconfig`):

   ```
   GOOGLE_CLIENT_ID = 1234567890-abc.apps.googleusercontent.com
   GOOGLE_REVERSED_CLIENT_ID = com.googleusercontent.apps.1234567890-abc
   ```

5. Jalankan `xcodegen generate` lagi, build, lalu buka **Kalender → Masuk dengan Google**.

Acara 14 hari ke depan disimpan di cache App Group supaya widget Agenda dan widget Produktivitas tetap tampil tanpa membuka app.

## Menambahkan widget

Tekan lama Home Screen → **+** → cari **Deskboard**. Untuk Lock Screen: tekan lama Lock Screen → **Sesuaikan** → tambahkan widget Tugas, Agenda, atau Pomodoro.

## Ide pengembangan berikutnya

- Sinkronisasi iCloud (CloudKit) antar perangkat
- Tugas berulang & pengingat per tugas
- Tema widget per-ukuran & widget yang bisa dikonfigurasi (AppIntentConfiguration)
- Versi iPad dengan desktop lebih lega dan multi-kolom
