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

template {
  destination          = "/run/observability/grafana/admin_user"
  perms                = "0440"
  error_on_missing_key = true
  contents             = <<-EOF
    {{- with secret "secret/data/observability" -}}
    {{ .Data.data.grafana_admin_user }}
    {{- end -}}
  EOF
}

template {
  destination          = "/run/observability/grafana/admin_password"
  perms                = "0440"
  error_on_missing_key = true
  contents             = <<-EOF
    {{- with secret "secret/data/observability" -}}
    {{ .Data.data.grafana_admin_password }}
    {{- end -}}
  EOF
}

template {
  destination          = "/run/observability/uptime-kuma/admin_user"
  perms                = "0440"
  error_on_missing_key = true
  contents             = <<-EOF
    {{- with secret "secret/data/observability" -}}
    {{ .Data.data.kuma_admin_user }}
    {{- end -}}
  EOF
}

template {
  destination          = "/run/observability/uptime-kuma/admin_password"
  perms                = "0440"
  error_on_missing_key = true
  contents             = <<-EOF
    {{- with secret "secret/data/observability" -}}
    {{ .Data.data.kuma_admin_password }}
    {{- end -}}
  EOF
}