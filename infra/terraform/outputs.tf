output "url_local" {
  description = "Cliente web en este equipo"
  value       = "http://localhost:${var.puerto_cliente}/login"
}

output "url_grafana" {
  description = "Tablero de Grafana (solo en este equipo)"
  value       = "http://localhost:3000"
}

output "url_prometheus" {
  description = "Prometheus (solo en este equipo)"
  value       = "http://localhost:9090"
}

locals {
  contenedores = concat(
    [
      docker_container.db.name,
      docker_container.api.name,
      docker_container.cliente.name,
      docker_container.tunel.name,
      docker_container.prometheus.name,
      docker_container.node_exporter.name,
      docker_container.blackbox.name,
      docker_container.grafana.name,
    ],
    [for t in docker_container.tunel_ci : t.name],
  )
}

output "contenedores" {
  description = "Contenedores creados por Terraform"
  value       = local.contenedores
}

output "comando_url_publica" {
  description = "Comando para ver la URL HTTPS que asigna Cloudflare"
  value       = "docker logs gestor-tunel"
}
