pid_file = "/run/vault-agent/pid"

vault {
  address = "https://vault:8200"
  ca_cert = "/certs/ca.crt"
}

auto_auth {
  method "cert" {
    mount_path = "auth/cert"
    config = {
      name        = "shared-agent"
      client_cert = "/certs/agent.crt"
      client_key  = "/certs/agent.key"
    }
  }

  sink "file" {
    config = {
      path = "/run/vault-agent/token"
    }
  }
}

template {
  source      = "/etc/vault/templates/gitea.env.ctmpl"
  destination = "/run/gitea/.env"
  perms       = 0600
}

template {
  source      = "/etc/vault/templates/komodo.env.ctmpl"
  destination = "/run/komodo/.env"
  perms       = 0600
}

template {
  source      = "/etc/vault/templates/keycloak.env.ctmpl"
  destination = "/run/keycloak/.env"
  perms       = 0640
}