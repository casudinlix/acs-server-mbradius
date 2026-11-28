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

## Login dan keamanan UI

UI dapat dibuka melalui `http://<alamat-server>:2005` dengan pemetaan port pada
contoh di atas. Setelah masuk menggunakan akun admin, segera ganti password
admin dengan password unik dan kuat. Password login UI berbeda dari kredensial
TR-069 yang dipakai modem.

## Koneksi TR-069

TR-069 memakai dua arah koneksi dengan tujuan dan kredensial berbeda:

| Arah | Parameter yang diatur | Fungsi |
| --- | --- | --- |
| Modem/CPE → ACS | `ManagementServer.URL`, `Username`, `Password` | Modem mengirim `Inform` dan sesi CWMP ke ACS. |
| ACS → modem/CPE | `ConnectionRequestURL`, `ConnectionRequestUsername`, `ConnectionRequestPassword` | ACS mengirim Connection Request agar modem segera membuka sesi CWMP baru. |

Nama lengkap parameter bergantung pada data model perangkat. Untuk TR-098
gunakan `InternetGatewayDevice.ManagementServer.*`; untuk TR-181 gunakan
`Device.ManagementServer.*`. Template contoh di repository menggunakan
`Device.*` untuk MikroTik dan `InternetGatewayDevice.*` untuk perangkat lain.

### Modem menghubungi ACS

Atur URL ACS pada modem agar mengarah ke alamat CWMP yang dapat dijangkau dari
jaringan modem. Contoh:

```text
http://acs.example.net:7547/
```

Port container CWMP adalah `7547`. Pastikan DNS, routing, firewall, dan NAT
mengizinkan koneksi dari modem ke port host yang dipetakan ke port tersebut.
Gunakan hostname/IP yang dapat diakses modem, bukan `localhost` atau alamat
internal Docker.

Nilai `AcsUser` dan `AcsPass` pada Provision mengisi parameter `Username` dan
`Password` milik `ManagementServer`. Keduanya adalah kredensial yang dikirim
modem saat mengautentikasi ke ACS; keduanya bukan username/password login UI
dan bukan kredensial Connection Request. Pada file template, nilainya dipasang
ke `const AcsUser` dan `const AcsPass`, sedangkan alamatnya dipasang ke
`const url`.

Secara default, GenieACS menerima koneksi CPE tanpa pemeriksaan username dan
password khusus. Jika autentikasi CPE diaktifkan melalui `Admin > Config` dengan
konfigurasi `cwmp.auth`, pastikan ekspresi autentikasinya menerima `AcsUser` dan
`AcsPass` yang diatur pada modem. Mengisi kedua nilai itu di modem saja tidak
mengaktifkan pemeriksaan autentikasi pada ACS. Jika autentikasi diaktifkan dan
nilainya tidak cocok, sesi CWMP ditolak.

URL `https://` hanya boleh digunakan jika endpoint CWMP benar-benar menyediakan
TLS dan modem mempercayai sertifikat ACS. Image ini tidak memasang sertifikat
TLS CWMP secara otomatis; siapkan TLS pada GenieACS atau reverse proxy sebelum
mengatur URL modem ke HTTPS.

### ACS menghubungi modem

`ConnectionRequestURL` dilaporkan oleh modem dan bersifat read-only. URL ini
harus dapat dijangkau dari host/container ACS melalui jaringan manajemen.
Parameter tersebut berbeda dari ACS URL dan tidak diisi dengan alamat server
ACS.

Nilai `ConnReqUser` dan `ConnReqPass` pada Provision mengisi
`ConnectionRequestUsername` dan `ConnectionRequestPassword` di modem. GenieACS
menggunakan pasangan ini untuk mengautentikasi Connection Request ke URL milik
modem. Pada file template, nilainya dipasang ke `ConnReqUser` dan `ConnReqPass`.
Untuk Connection Request berbasis HTTP, TR-069 menetapkan HTTP GET dan HTTP
Digest Authentication. Port dan path mengikuti `ConnectionRequestURL` yang
dilaporkan masing-masing modem; jangan menganggapnya selalu port `7547`.

ACS harus memiliki jalur jaringan masuk ke alamat dan port Connection Request
modem. Jika modem berada di balik NAT/CGNAT tanpa jalur masuk, Connection
Request dari ACS tidak akan sampai; modem masih dapat membuka sesi melalui
Periodic Inform. Gunakan jaringan manajemen, VPN, atau pengaturan routing/NAT
yang sesuai dengan kebijakan jaringan.

### Mengisi dan menerapkan Provision

Template [`Provision_Auto_Ganti_Nama_Wifi.sample.txt`](Provision_Auto_Ganti_Nama_Wifi.sample.txt)
menggunakan lima variabel berikut. Isi semuanya dengan kredensial dan alamat
yang sesuai dengan jaringan serta konfigurasi modem:

| Variabel | Mengisi parameter TR-069 |
| --- | --- |
| `PROVISION_ACS_URL` | `ManagementServer.URL` |
| `PROVISION_ACS_USER` | `ManagementServer.Username` |
| `PROVISION_ACS_PASS` | `ManagementServer.Password` |
| `PROVISION_CONN_REQ_USER` | `ManagementServer.ConnectionRequestUsername` |
| `PROVISION_CONN_REQ_PASS` | `ManagementServer.ConnectionRequestPassword` |

Semua variabel harus tersedia saat container dimulai agar template dirender.
Simpan kredensial sebagai environment variables lokal atau file environment
yang tidak dimasukkan ke Git. Skrip menghasilkan
`/opt/genieacs/runtime/Provision_Auto_Ganti_Nama_Wifi.txt` dengan permission
terbatas; file itu **tidak otomatis dimasukkan ke database GenieACS**.

Salin kode hasil render ke Provision melalui UI GenieACS, lalu kaitkan Provision
tersebut ke Preset yang cocok dengan perangkat dan event yang diinginkan.
Provision dapat dijalankan berkali-kali, jadi pastikan preset hanya mencakup
perangkat yang memang boleh menerima perubahan tersebut. Atur interval
Periodic Inform sesuai kapasitas jaringan dan kebijakan operasional; contoh
template menggunakan `200` detik.

**Periksa isi template sebelum mengaktifkannya.** Selain pengaturan TR-069,
template contoh mengganti SSID menjadi `ACS_AUTO` dan mengatur WiFi terbuka
tanpa password untuk perangkat non-MikroTik. Hapus atau sesuaikan bagian WiFi
jika konfigurasi itu tidak diinginkan.

Setelah Provision aktif, verifikasi nilai `ManagementServer.URL` pada modem,
pastikan modem muncul di tab **Devices**, lalu uji Connection Request. Saat
berhasil, modem menerima request dan memulai sesi CWMP baru ke ACS dengan event
`6 CONNECTION REQUEST`.

Referensi:

- [GenieACS: CPE Authentication](https://docs.genieacs.com/en/stable/cpe-authentication.html)
- [GenieACS: Provisions](https://docs.genieacs.com/en/stable/provisions.html)
- [Broadband Forum: TR-069 Issue 1 Amendment 6](https://www.broadband-forum.org/pdfs/tr-069-1-6-0.pdf)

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
