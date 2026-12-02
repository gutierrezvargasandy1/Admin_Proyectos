# ---------------------------------------------------------------------------
# Infraestructura del Gestor de Proyectos declarada con Terraform
#   - Redes: gestor-net (aplicacion) y monitoreo
#   - Volumenes persistentes para MariaDB, Prometheus y Grafana
#   - Microservicios: base de datos, API REST y cliente web, con healthcheck,
#     limite de memoria, reinicio automatico y rotacion de registros
#   - Tunel de Cloudflare: publica el cliente web en internet por HTTPS
# Las imagenes propias se construyen antes con infra/scripts/desplegar.ps1
# ---------------------------------------------------------------------------

locals {
  registros = {
    "max-size" = "10m"
    "max-file" = "3"
  }
}

# ---------------------------------------------------------------- redes y volumenes

resource "docker_network" "gestor" {
  name   = "gestor-net"
  driver = "bridge"
}

resource "docker_network" "monitoreo" {
  name   = "monitoreo"
  driver = "bridge"
}

resource "docker_volume" "db" {
  name = "gestor-db-data"
}

# ---------------------------------------------------------------- imagenes

# Imagenes propias: deben existir en el equipo antes de aplicar
data "docker_image" "db" {
  name = "gestor-db:${var.version_imagenes}"
}

data "docker_image" "api" {
  name = "gestor-api:${var.version_imagenes}"
}

data "docker_image" "cliente" {
  name = "gestor-cliente:${var.version_imagenes}"
}

# Cuando se reconstruye una imagen propia cambia su identificador y se recrea su contenedor
resource "terraform_data" "version_db" {
  input = data.docker_image.db.id
}

resource "terraform_data" "version_api" {
  input = data.docker_image.api.id
}

resource "terraform_data" "version_cliente" {
  input = data.docker_image.cliente.id
}

resource "docker_image" "cloudflared" {
  name         = "cloudflare/cloudflared:2026.11.2"
  keep_locally = true
}

# ---------------------------------------------------------------- microservicios

resource "docker_container" "db" {
  name         = "gestor-db"
  image        = data.docker_image.db.name
  restart      = "unless-stopped"
  memory       = 256
  log_driver   = "json-file"
  log_opts     = local.registros
  wait         = true
  wait_timeout = 180

  command = ["--innodb-buffer-pool-size=64M", "--performance-schema=OFF", "--max-connections=60"]

  env = [
    "MARIADB_ROOT_PASSWORD=${var.db_root_password}",
    "MARIADB_DATABASE=db_cbtis",
    "MARIADB_USER=${var.db_usuario}",
    "MARIADB_PASSWORD=${var.db_password}",
  ]

  healthcheck {
    test         = ["CMD", "healthcheck.sh", "--connect", "--innodb_initialized"]
    interval     = "10s"
    timeout      = "5s"
    start_period = "30s"
    retries      = 10
  }

  volumes {
    volume_name    = docker_volume.db.name
    container_path = "/var/lib/mysql"
  }

  # Solo para verificar desde este equipo (suite de pruebas); no se publica a la red
  ports {
    internal = 3306
    external = 3308
    ip       = "127.0.0.1"
  }

  networks_advanced {
    name = docker_network.gestor.name
  }

  lifecycle {
    replace_triggered_by = [terraform_data.version_db]
  }
}

resource "docker_container" "api" {
  name         = "gestor-api"
  image        = data.docker_image.api.name
  restart      = "unless-stopped"
  memory       = 512
  log_driver   = "json-file"
  log_opts     = local.registros
  wait         = true
  wait_timeout = 300

  env = [
    "DB_URL=jdbc:mariadb://gestor-db:3306/db_cbtis",
    "DB_USER=${var.db_usuario}",
    "DB_PASSWORD=${var.db_password}",
  ]

  healthcheck {
    test         = ["CMD-SHELL", "wget -q -O /dev/null http://localhost:9081/actuator/health || exit 1"]
    interval     = "15s"
    timeout      = "5s"
    start_period = "60s"
    retries      = 10
  }

  # Solo para verificar desde este equipo (suite de pruebas); no se publica a la red
  ports {
    internal = 8081
    external = 8091
    ip       = "127.0.0.1"
  }

  networks_advanced {
    name = docker_network.gestor.name
  }

  depends_on = [docker_container.db]

  lifecycle {
    replace_triggered_by = [terraform_data.version_api]
  }
}

resource "docker_container" "cliente" {
  name         = "gestor-cliente"
  image        = data.docker_image.cliente.name
  restart      = "unless-stopped"
  memory       = 448
  log_driver   = "json-file"
  log_opts     = local.registros
  wait         = true
  wait_timeout = 300

  env = [
    "API_URL=http://gestor-api:8081",
    "SERVER_FORWARDHEADERSSTRATEGY=native",
  ]

  healthcheck {
    test         = ["CMD-SHELL", "wget -q -O /dev/null http://localhost:9082/actuator/health || exit 1"]
    interval     = "15s"
    timeout      = "5s"
    start_period = "60s"
    retries      = 10
  }

  ports {
    internal = 8082
    external = var.puerto_cliente
  }

  networks_advanced {
    name = docker_network.gestor.name
  }

  depends_on = [docker_container.api]

  lifecycle {
    replace_triggered_by = [terraform_data.version_cliente]
  }
}

# ---------------------------------------------------------------- publicacion en internet

# Tunel rapido de Cloudflare: conexion de salida, HTTPS y sin abrir puertos del modem
resource "docker_container" "tunel" {
  name       = "gestor-tunel"
  image      = docker_image.cloudflared.image_id
  restart    = "unless-stopped"
  memory     = 64
  log_driver = "json-file"
  log_opts   = local.registros

  command = ["tunnel", "--no-autoupdate", "--url", "http://gestor-cliente:8082"]

  networks_advanced {
    name = docker_network.gestor.name
  }

  depends_on = [docker_container.cliente]
}

# Tuneles opcionales para Jenkins y SonarQube (variable publicar_ci).
# Jenkins y SonarQube siguen en sus contenedores; el tunel llega a ellos por los puertos del equipo.
resource "docker_container" "tunel_ci" {
  for_each = var.publicar_ci ? { jenkins = 8080, sonar = 9000 } : {}

  name       = "gestor-tunel-${each.key}"
  image      = docker_image.cloudflared.image_id
  restart    = "unless-stopped"
  memory     = 64
  log_driver = "json-file"
  log_opts   = local.registros

  command = ["tunnel", "--no-autoupdate", "--url", "http://host.docker.internal:${each.value}"]
}
