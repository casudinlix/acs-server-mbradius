# GenieACS Server

Image Docker ini menjalankan GenieACS 1.2.16 bersama MongoDB 9.0.8 dalam satu
container. Layanan ini menyediakan ACS untuk mengelola perangkat CPE melalui
TR-069.

## Layanan dan port

| Layanan | Port container | Kegunaan |
| --- | ---: | --- |
| CWMP | `7547` | Koneksi perangkat CPE ke ACS |
| NBI | `7557` | Northbound API GenieACS |
| File Server | `7567` | Transfer file ke dan dari perangkat |
| UI | `3000` | Antarmuka web GenieACS |

## Menjalankan image

Contoh berikut menjalankan image yang dipublikasikan dan menyimpan database,
log, serta konfigurasi di Docker named volumes:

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

UI dapat dibuka melalui `http://<alamat-server>:2005`. Ganti alamat dan port
host sesuai kebutuhan. Buat aturan firewall untuk port yang ingin diakses dari
jaringan luar.

Untuk langkah instalasi, pembaruan image, dan catatan kompatibilitas MongoDB,
lihat [DOCKER-DEPLOYMENT.md](DOCKER-DEPLOYMENT.md).

## Data dan konfigurasi

- MongoDB menyimpan database GenieACS di `/data/db`.
- Log MongoDB dan GenieACS disimpan di `/data/logs`.
- Konfigurasi GenieACS, termasuk secret UI JWT yang dibuat saat boot pertama,
  disimpan di `/opt/genieacs/config`.
- Seed untuk collection `config`, `virtualParameters`, `presets`, dan
  `provisions` berada di folder [`parameter/`](parameter/). Bootstrap hanya
  mengisi collection yang masih kosong.

Pertahankan ketiga volume tersebut saat mengganti atau memperbarui container
agar data tetap tersedia. Panduan seed dan perintah pemeriksaannya ada di
[`parameter/README.md`](parameter/README.md).

Jangan pasang langsung volume database dari MongoDB 4.4 ke image ini. Migrasi
ke MongoDB 9.0 harus melewati versi mayor secara berurutan; lihat catatan di
[`DOCKER-DEPLOYMENT.md`](DOCKER-DEPLOYMENT.md) sebelum memindahkan data lama.

## Build image

Dari direktori repository:

```bash
docker build -t genieacs-server .
```

## Log dan pemeriksaan

Lihat log startup dan status layanan:

```bash
docker logs genieacs-server
```

Container dinyatakan sehat setelah MongoDB merespons pemeriksaan koneksi dan UI
GenieACS dapat diakses.
