# GenieACS Docker Image: Build dan Deployment

Image yang dipublikasikan:

```text
tribuanacloud/genieacs-server:v1
```

Image ini menjalankan GenieACS 1.2.16 dan MongoDB 9.0.8. Bootstrap memakai
`mongosh` dan MongoDB Database Tools yang tersedia di image MongoDB resmi.

## Build dan push di server

Masuk ke folder source `acs-registry`, lalu build dan push:

```bash
cd ~/acs-registry
docker build -t tribuanacloud/genieacs-server:v1 .
docker push tribuanacloud/genieacs-server:v1
```

MongoDB 9.0 memerlukan CPU dengan AVX. Pastikan host tujuan mendukung AVX
sebelum menjalankan image.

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

## Migrasi dari MongoDB 4.4

Jangan gunakan volume database MongoDB 4.4 langsung dengan image ini. MongoDB
hanya mendukung peningkatan ke versi mayor berikutnya. Migrasi ke 9.0 harus
dilakukan bertahap melalui MongoDB 5.0, 6.0, 7.0, dan 8.0, termasuk pembaruan
*feature compatibility version* (FCV) pada tiap tahap sesuai panduan resmi
MongoDB. Buat dan verifikasi backup sebelum memulai migrasi.

Jalankan image baru terlebih dahulu dengan volume baru untuk uji coba. Jangan
menghapus volume lama sampai migrasi dan pemeriksaan data selesai.
