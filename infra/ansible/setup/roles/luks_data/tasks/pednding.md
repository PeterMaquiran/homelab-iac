backup the haeder.

sudo install -d -m 700 /root/luks-backup
sudo cryptsetup luksHeaderBackup /srv/infra/data.img \
  --header-backup-file /root/luks-backup/node-01-luks-header.bak