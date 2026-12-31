# Marble Thermal Tuner (LineageOS)

Modul **KernelSU** untuk mengatur batas thermal throttling **POCO F5 / Redmi Note 12 Turbo (`marble`)** di **LineageOS 24** (Android 16), dengan WebUI telemetri, pengaturan suhu bebas 38–55°C, hot reload tanpa reboot, dan persistensi setelah reboot.

> Dibuat untuk LineageOS. Untuk HyperOS lihat repo referensi [luthfeew/marble-thermal-tuner](https://github.com/luthfeew/marble-thermal-tuner).

## Cara Kerja Singkat

- Di LineageOS, `init.xiaomi_sm8450.rc` mengunci `sconfig=20` (`thermal-mgame.conf`) setelah boot. Jadi config game utama yang dipakai `mi_thermald` adalah `thermal-mgame.conf`.
- `mi_thermald` membaca file dari `/data/vendor/thermal/config/` **lebih dulu** sebelum `/vendor/etc/`. Modul ini menaruh config terenkripsi (AES-128-CBC, key = IV = `thermalopenssl.h`, PKCS#7) ke folder override tersebut.
- **Systemless & aman OTA:** tidak menulis ke `/vendor`, tidak butuh bind mount atau metamodule.
- 7 config yang di-override: `thermal-mgame.conf`, `thermal-hp-mgame.conf`, `thermal-tgame.conf`, `thermal-cgame.conf`, `thermal-per-cgame.conf`, `thermal-yuanshen.conf`, `thermal-per-normal.conf`.
- Yang **tidak** disentuh: `MONITOR-BAT` (proteksi pengisian baterai), `MONITOR-BCL` (brownout), `thermal-normal.conf` (pemakaian harian), kamera, dan batas keras kernel/silicon.

## Mode & Batas Suhu

| Mode | Dasar | Perilaku |
| --- | --- | --- |
| **Stock** | — | Hapus override, kembali 100% ke config asli `/vendor/etc`. |
| **Seimbang** | 46°C | Target frekuensi konservatif. Di 46°C: cpu4 1.88 GHz, cpu7 1.88 GHz, lalu turun bertahap. GPU mulai 48°C, layar redup mulai 45°C, hotplug 51°C. |
| **Performa** | 49°C | Target frekuensi tinggi. Di 49°C: cpu4 2.00 GHz, cpu7 2.13 GHz, lalu turun bertahap. GPU mulai 50°C, layar 49°C, hotplug 52.5°C. |
| **Bypass** | 90°C | Ambang throttle userspace dinaikkan ke 90°C. **Hanya dengan pendingin aktif** (fan/peltier/cooler). |

### Slider Suhu (38–55°C)

Di mode **Seimbang** dan **Performa**, slider menggeser semua ambang `trig`/`clr` pada blok throttle (CPU big/prime, GPU, backlight, hotplug, `TEMP_STATE`, `BOOST_LIMIT`) sebesar selisih suhu dari dasar mode:

- **Seimbang**: `Δ = T - 46`
- **Performa**: `Δ = T - 49`

Contoh: Performa di 46°C → semua ambang Performa turun 3°C, sehingga CPU mulai throttle di 46°C dengan target frekuensi Performa. Bypass tidak memakai slider.

Semua profil sudah dihitung & dienkripsi saat build (`profiles/`), jadi saat diterapkan di HP tidak perlu enkripsi on-device.

## Fitur WebUI

- Telemetri live tiap 3 detik: suhu board (`VIRTUAL-SENSOR0`), baterai NTC, CPU die max, ceiling `cpu4`/`cpu7`, `sconfig` + nama config, PID `mi_thermald`, jumlah file override (`0/7`–`7/7`), dan status cocok (`matched 7/7`).
- Pilih mode + slider suhu, lalu **Terapkan & Hot Reload** (±1–2 detik): tulis override → stop `mi_thermald` → start → tulis ulang `sconfig` → verifikasi PID & 7/7 file cocok.
- Konfirmasi khusus sebelum mengaktifkan **Bypass**.
- Log output apply bisa ditutup/dibuka; pengaturan tersimpan otomatis dan dipulihkan saat reboot.
- 100% offline, satu file `webroot/index.html`, tanpa dependensi eksternal.

## Instal

1. Pastikan sudah root **KernelSU** (versi dengan WebUI).

   > Jika modul HyperOS lama (`marble_thermal_tuner`) masih terpasang, **uninstall dulu** dan reboot agar tidak bentrok.

2. Flash `dist/Marble-Thermal-Tuner-LOS-v1.0.zip` lewat **KernelSU Manager → Modules → Install**.
3. Reboot (atau langsung lanjut jika hot install jalan).
4. Buka **KernelSU Manager → Modules → Marble Thermal Tuner (LineageOS) → WebUI**.
5. Pilih mode & suhu, tekan **Terapkan & Hot Reload**.
6. Untuk kembali normal, pilih **Stock** lalu terapkan. Uninstall modul juga otomatis menghapus override dan me-restart `mi_thermald`.

Profil default setelah instal adalah **Stock** (belum ada perubahan sampai kamu memilih di WebUI).

## Build dari Source

Butuh Python 3 dan PyCryptodome:

```bash
python -m pip install pycryptodome
python tools/package.py
```

Output: `dist/Marble-Thermal-Tuner-LOS-v<version>.zip`.

Langkah manual:

```bash
python tools/gen_profiles.py   # hasilkan profiles/ (259 file .conf + manifest.txt)
python tools/package.py        # generate ulang + zip
```

`tools/gen_profiles.py` membaca template plaintext di `tools/templates/{balanced,performance,bypass}/`, menggeser `trig`/`clr`, memvalidasi struktur, lalu mengenkripsi AES-128-CBC + PKCS#7. Pada suhu dasar (`balanced/t46`, `performance/t49`) dan `bypass`, file terenkripsi yang dihasilkan **byte-identik** dengan preset referensi `luthfeew/marble-thermal-tuner`.

## Struktur File

```
module.prop              identitas modul (id: marble_thermal_tuner_los)
customize.sh             installer: cek device, set permission, simpan profil lama
common.sh                konstanta & helper shell (profil, override dir, restart daemon)
apply.sh                 apply profil + hot reload (atau mode files untuk boot awal)
status.sh                output JSON untuk WebUI
post-fs-data.sh          taruh override lebih awal sebelum mi_thermald start
service.sh               tunggu boot_completed, verifikasi & hot reload
hotinstall.sh            hook hot install KernelSU
uninstall.sh             hapus override & state, restart mi_thermald
webroot/index.html       WebUI KernelSU (inline CSS/JS, offline)
tools/gen_profiles.py    generator profil terenkripsi
tools/package.py         builder zip modul
tools/templates/         template plaintext Seimbang/Performa/Bypass
profiles/                (generated) profil terenkripsi per mode & suhu
dist/                    (generated) zip siap flash
```

State & log di perangkat:

- `/data/adb/marble_thermal_tuner_los/profile` → profil aktif (mis. `balanced:46`)
- `/data/adb/marble_thermal_tuner_los/apply.log` → 80 baris log terakhir
- `/data/vendor/thermal/config/thermal-*.conf` → file override yang sedang aktif

## Troubleshooting

- **Status "Belum aktif penuh" / PID mati**: cek log di WebUI atau `cat /data/adb/marble_thermal_tuner_los/apply.log`. Pastikan `/vendor/bin/mi_thermald` ada dan service `mi_thermald` jalan (`getprop init.svc.mi_thermald`).
- **Test manual lewat shell root**:

  ```sh
  /system/bin/sh /data/adb/modules/marble_thermal_tuner_los/status.sh
  /system/bin/sh /data/adb/modules/marble_thermal_tuner_los/apply.sh balanced:46 hot
  ```

- **`sconfig` tidak 20**: di LineageOS biasanya tetap 20 (`mgame`). Modul menulis ulang `sconfig` terakhir setelah restart; jika kamu mengubah `sconfig` manual ke scene lain, config scene itu juga sudah di-override (7 file di atas) bila termasuk.
- **File override tidak terbaca `mi_thermald`**: pastikan file berada di `/data/vendor/thermal/config/` dengan mode `0644` dan folder `0771 root:system`. Modul sudah mengatur ini; cek label SELinux dengan `ls -Z /data/vendor/thermal/config` (harus `thermal_data_file`).
- **Masih terasa seperti stock**: cek `sconfig` dan pastikan mode bukan Stock; di LineageOS `thermal-mgame.conf` adalah yang aktif saat `sconfig=20`. Pastikan juga modul HyperOS lama tidak terpasang bersamaan.

## Peringatan

- Suhu board tinggi (≥ 52°C) atau mode **Bypass** hanya untuk dipakai dengan pendingin eksternal. Panas berlebih mempercepat degradasi baterai dan komponen.
- Modul ini hanya mengubah batas throttling userspace milik `mi_thermald`; batas keras kernel/silicon tetap aktif, tetapi tidak ada jaminan kerusakan perangkat akibat pemakaian ekstrem.
- Gunakan dengan risiko sendiri.

## Kredit

- Preset dasar Seimbang/Performa/Bypass diambil dari [luthfeew/marble-thermal-tuner](https://github.com/luthfeew/marble-thermal-tuner) (HyperOS).
- Skema enkripsi `mi_thermald`: AES-128-CBC, key = IV = `thermalopenssl.h` (publik dari reverse engineering `mi_thermald`).
