variable "docker_host" {
  description = "Motor de Docker (Docker Desktop en Windows: npipe; en Linux: unix:///var/run/docker.sock)"
  type        = string
  default     = "npipe:////./pipe/docker_engine"
}

variable "version_imagenes" {
  description = "Etiqueta de las imagenes propias (gestor-db, gestor-api y gestor-cliente)"
  type        = string
  default     = "1.0"
}

variable "puerto_cliente" {
  description = "Puerto del equipo donde se publica el cliente web"
  type        = number
  default     = 8092
}

variable "db_usuario" {
  description = "Usuario de MariaDB que usa la API"
  type        = string
  default     = "gestor"
}

variable "db_root_password" {
  description = "Contrasena de root de MariaDB"
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.db_root_password) >= 12
    error_message = "La contrasena de root debe tener al menos 12 caracteres."
  }
}

variable "db_password" {
  description = "Contrasena del usuario de la aplicacion en MariaDB"
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.db_password) >= 12
    error_message = "La contrasena de la base de datos debe tener al menos 12 caracteres."
  }
}

variable "grafana_admin_password" {
  description = "Contrasena del usuario admin de Grafana"
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.grafana_admin_password) >= 12
    error_message = "La contrasena de Grafana debe tener al menos 12 caracteres."
  }
}

variable "publicar_ci" {
  description = "Si es true, publica Jenkins y SonarQube con sus propios tuneles de Cloudflare"
  type        = bool
  default     = false
}
