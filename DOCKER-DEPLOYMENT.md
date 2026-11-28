# GenieACS Docker Image: Build dan Deployment

Image yang dipublikasikan:

```text
tribuanacloud/genieacs-server:v1
```

Image ini menjalankan GenieACS 1.2.16 dan MongoDB 4.4.30.

## Build dan push di server

Masuk ke folder source `acs-registry`, lalu build dan push:

```bash
cd ~/acs-registry
docker build -t tribuanacloud/genieacs-server:v1 .
docker push tribuanacloud/genieacs-server:v1
```

## Hasil perbaikan provisioning awal

Provisioning awal sebelumnya gagal karena MongoDB 7 berhenti dengan `SIGILL` pada CPU virtual server `member-area` yang tidak menyediakan AVX. Image ini memakai MongoDB 4.4.30 agar dapat berjalan pada CPU tersebut.

Bootstrap sekarang memakai `mongo` shell yang sesuai dengan MongoDB 4.4. Seed untuk collection `config`, `virtualParameters`, `presets`, dan `provisions` berhasil dimuat saat pengujian awal.

Image juga mencegah file npm cache masuk ke volume database `/data/db`.

## Uji di server `member-area`

Image diuji dengan port host alternatif agar tidak berbenturan dengan ACS yang sedang berjalan:

| Layanan | Port host untuk uji | Port container |
| --- | ---: | ---: |
| CWMP | 17547 | 7547 |
| NBI | 17557 | 7557 |
| File Server | 17567 | 7567 |
| UI | 12005 | 3000 |

Hasil pengujian: container sehat, UI merespons HTTP 200, dan empat collection seed berhasil diimpor. Container ACS yang sudah ada tetap berjalan.

## Instalasi di PC klien

Jalankan perintah berikut. Docker akan membuat named volume yang diperlukan jika belum tersedia:

```bash
docker run -d \
  --name genieacs-server \
  --restart unless-stopped \
  -p 7547:7547 \
  -p 7557:7557 \
  -p 7567:7567 \
  -p 2005:3000 \
  -v genieacs_db:/data/db \
  -v genieacs_logs:/data/logs \
  -v genieacs_config:/opt/genieacs/config \
  tribuanacloud/genieacs-server:v1
```

Untuk memastikan Docker mengambil image `v1` terbaru sebelum membuat container:

```bash
docker pull tribuanacloud/genieacs-server:v1
```

Jika container dengan nama `genieacs-server` sudah ada, hapus container tersebut sebelum menjalankan ulang perintah instalasi. Pertahankan volume `genieacs_db`, `genieacs_logs`, dan `genieacs_config` agar data tetap tersimpan.

## Catatan kompatibilitas

MongoDB 4.4 sudah berakhir masa dukungannya. Versi tersebut digunakan untuk kompatibilitas dengan CPU server `member-area` yang tidak menyediakan AVX. Jangan gunakan volume data yang pernah dibuka MongoDB 5.0 atau versi lebih baru dengan image ini; downgrade data MongoDB tidak didukung.
