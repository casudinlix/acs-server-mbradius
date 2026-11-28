# GenieACS Parameter Configuration

Folder ini berisi data awal (*seed*) untuk database GenieACS. Saat container
`genieacs-server` mulai, seed diperiksa setelah MongoDB siap dan sebelum
layanan GenieACS dijalankan.

## File seed

| File | MongoDB collection |
| --- | --- |
| `config.bson` | `config` |
| `virtualParameters.bson` | `virtualParameters` |
| `presets.bson` | `presets` |
| `provisions.bson` | `provisions` |

Setiap file BSON diimpor ke database `genieacs` dengan nama collection yang
sama. File metadata `.metadata.json` menyertai file BSON sebagai informasi
collection hasil ekspor.

## Perilaku bootstrap

Bootstrap bersifat *additive* dan aman dijalankan berulang kali:

- Collection yang sudah berisi satu atau lebih dokumen dilewati dan dibiarkan
  apa adanya.
- Seed hanya diimpor ke collection yang masih kosong.
- Collection yang tidak memiliki file seed atau memiliki file seed kosong
  dilewati.
- Proses tidak menghapus collection atau dokumen dan tidak menggunakan
  `mongorestore --drop`.
- Opsi `--reapply` ditolak agar data yang sudah ada tidak tertimpa.

Jika bootstrap gagal, layanan GenieACS tidak akan dijalankan. Periksa log
startup untuk melihat collection yang diimpor atau alasan kegagalannya.

## Memeriksa status seed

Lihat hasil bootstrap saat startup:

```bash
docker logs genieacs-server
```

Untuk memeriksa collection yang masih kosong tanpa mengimpor data:

```bash
docker exec genieacs-server /opt/script/bootstrap-parameters.sh --check
```

Opsi `--check` menunggu MongoDB siap, lalu melaporkan collection yang akan
mendapat seed. Opsi ini tidak mengubah database. Skrip juga dapat dijalankan
kembali tanpa `--check` untuk mengisi collection yang masih kosong:

```bash
docker exec genieacs-server /opt/script/bootstrap-parameters.sh
```

Untuk panduan menjalankan image, lihat
[`DOCKER-DEPLOYMENT.md`](../DOCKER-DEPLOYMENT.md).

## Sumber

Parameter awal diadaptasi dari:

- [alijayanet/genieacs](https://github.com/alijayanet/genieacs)
- [beryindo/genieacs](https://github.com/beryindo/genieacs)
- R-Tech
