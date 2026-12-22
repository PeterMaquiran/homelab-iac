ui            = false
disable_mlock = true
api_addr      = "http://vault-kms:8200"

storage "file" { path = "/vault/data" }

listener "tcp" {
  address     = "0.0.0.0:8200"
  tls_disable = 1   # internal network only; real KMS would be TLS
}