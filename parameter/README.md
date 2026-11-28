# GenieACS Parameter Configuration

Parameter dari folder ini otomatis diperiksa ketika `genieacs-server` startup
setelah MongoDB siap. Collection yang diperiksa: `config`, `virtualParameters`,
`presets`, dan `provisions`.

**Tidak ada reset data.** Setiap collection yang sudah berisi dokumen akan
dilewati; hanya collection kosong yang mendapat seed dari BSON. Perintah
`--reapply` sengaja ditolak. Import tidak memakai `--drop`.

Lihat status bootstrap melalui `docker logs genieacs-server`. Untuk simulasi:

```bash
docker exec genieacs-server /opt/script/bootstrap-parameters.sh --check
```

Keterangan setup baru, kompatibilitas MongoDB, dan backup ada di
[`docs/MONGODB_BOOTSTRAP.md`](../docs/MONGODB_BOOTSTRAP.md).

Sumber parameter awal:
- https://github.com/alijayanet/genieacs
- https://github.com/beryindo/genieacs
- R-Tech
