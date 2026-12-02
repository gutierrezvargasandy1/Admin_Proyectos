terraform {
  required_version = ">= 1.9.0"

  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 4.6"
    }
  }
}

# Motor de Docker donde se crea la infraestructura (Docker Desktop del equipo servidor)
provider "docker" {
  host = var.docker_host
}
