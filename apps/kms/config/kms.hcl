ui            = false
disable_mlock = true
api_addr      = "https://vault-kms:8200"

storage "file" {
  path = "/vault/data"
}

listener "tcp" {
  address                            = "0.0.0.0:8200"
  tls_cert_file                      = "/certs/kms.crt"
  tls_key_file                       = "/certs/kms.key"
  tls_client_ca_file                 = "/certs/ca.crt"
  tls_require_and_verify_client_cert = true
  tls_min_version                    = "tls13"
}