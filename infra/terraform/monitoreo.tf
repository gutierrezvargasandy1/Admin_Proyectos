# ---------------------------------------------------------------------------
# Monitoreo: Prometheus, node-exporter, blackbox-exporter y Grafana
# La configuracion se copia dentro de cada contenedor desde infra/monitoreo;
# si un archivo cambia, Terraform recrea el contenedor con la version nueva.
# Prometheus y Grafana solo escuchan en 127.0.0.1 del equipo.
# ---------------------------------------------------------------------------

locals {
  monitoreo = "${path.module}/../monitoreo"
}

resource "docker_volume" "prometheus" {
  name = "prometheus-data"
}

resource "docker_volume" "grafana" {
  name = "grafana-data"
}

resource "docker_image" "prometheus" {
  name         = "prom/prometheus:v3.16.0"
  keep_locally = true
}

resource "docker_image" "node_exporter" {
  name         = "prom/node-exporter:v1.12.1"
  keep_locally = true
}

resource "docker_image" "blackbox" {
  name         = "prom/blackbox-exporter:v0.29.1"
  keep_locally = true
}

resource "docker_image" "grafana" {
  name         = "grafana/grafana:12.4.15"
  keep_locally = true
}

resource "docker_container" "prometheus" {
  name       = "prometheus"
  image      = docker_image.prometheus.image_id
  restart    = "unless-stopped"
  memory     = 384
  log_driver = "json-file"
  log_opts   = local.registros

  command = [
    "--config.file=/etc/prometheus/prometheus.yml",
    "--storage.tsdb.path=/prometheus",
    "--storage.tsdb.retention.time=7d",
    "--storage.tsdb.retention.size=512MB",
    "--web.enable-lifecycle",
  ]

  upload {
    file    = "/etc/prometheus/prometheus.yml"
    content = file("${local.monitoreo}/prometheus/prometheus.yml")
  }

  upload {
    file    = "/etc/prometheus/alertas.yml"
    content = file("${local.monitoreo}/prometheus/alertas.yml")
  }

  volumes {
    volume_name    = docker_volume.prometheus.name
    container_path = "/prometheus"
  }

  ports {
    internal = 9090
    external = 9090
    ip       = "127.0.0.1"
  }

  networks_advanced {
    name = docker_network.gestor.name
  }

  networks_advanced {
    name = docker_network.monitoreo.name
  }
}

# Recursos de la maquina virtual de Docker Desktop: CPU, memoria, disco y red
resource "docker_container" "node_exporter" {
  name       = "node-exporter"
  image      = docker_image.node_exporter.image_id
  restart    = "unless-stopped"
  memory     = 48
  log_driver = "json-file"
  log_opts   = local.registros
  pid_mode   = "host"

  command = ["--path.rootfs=/host"]

  volumes {
    host_path      = "/"
    container_path = "/host"
    read_only      = true
  }

  networks_advanced {
    name = docker_network.monitoreo.name
  }
}

resource "docker_container" "blackbox" {
  name       = "blackbox-exporter"
  image      = docker_image.blackbox.image_id
  restart    = "unless-stopped"
  memory     = 48
  log_driver = "json-file"
  log_opts   = local.registros

  upload {
    file    = "/etc/blackbox_exporter/config.yml"
    content = file("${local.monitoreo}/blackbox/blackbox.yml")
  }

  networks_advanced {
    name = docker_network.gestor.name
  }

  networks_advanced {
    name = docker_network.monitoreo.name
  }
}

resource "docker_container" "grafana" {
  name       = "grafana"
  image      = docker_image.grafana.image_id
  restart    = "unless-stopped"
  memory     = 192
  log_driver = "json-file"
  log_opts   = local.registros

  env = [
    "GF_SECURITY_ADMIN_USER=admin",
    "GF_SECURITY_ADMIN_PASSWORD=${var.grafana_admin_password}",
    "GF_USERS_ALLOW_SIGN_UP=false",
    "GF_ANALYTICS_REPORTING_ENABLED=false",
    "GF_ANALYTICS_CHECK_FOR_UPDATES=false",
    "GF_DASHBOARDS_DEFAULT_HOME_DASHBOARD_PATH=/etc/grafana/provisioning/dashboards/gestor-operacion.json",
  ]

  upload {
    file    = "/etc/grafana/provisioning/datasources/prometheus.yml"
    content = file("${local.monitoreo}/grafana/provisioning/datasources/prometheus.yml")
  }

  upload {
    file    = "/etc/grafana/provisioning/dashboards/tableros.yml"
    content = file("${local.monitoreo}/grafana/provisioning/dashboards/tableros.yml")
  }

  upload {
    file    = "/etc/grafana/provisioning/dashboards/gestor-operacion.json"
    content = file("${local.monitoreo}/grafana/dashboards/gestor-operacion.json")
  }

  volumes {
    volume_name    = docker_volume.grafana.name
    container_path = "/var/lib/grafana"
  }

  ports {
    internal = 3000
    external = 3000
    ip       = "127.0.0.1"
  }

  networks_advanced {
    name = docker_network.monitoreo.name
  }

  depends_on = [docker_container.prometheus]
}
