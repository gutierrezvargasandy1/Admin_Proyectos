# Infraestructura y operación del Gestor de Proyectos

Todo el entorno se declara con Terraform usando el proveedor de Docker: redes, volúmenes,
los tres microservicios, el túnel de Cloudflare y la pila de monitoreo. Se ejecuta en un
equipo con Docker Desktop y el cliente web queda publicado en internet por HTTPS mediante
un túnel rápido de Cloudflare (`*.trycloudflare.com`).

| Carpeta | Contenido |
|---|---|
| `terraform/` | Infraestructura como código (proveedor `kreuzwerker/docker`) |
| `monitoreo/` | Configuración de Prometheus, reglas de alerta, Blackbox Exporter y Grafana |
| `ci/` | Validador de configuración y umbral de Semgrep usados por Jenkins |
| `k6/` | Prueba de carga |
| `scripts/` | Despliegue y exportación de registros (PowerShell) |
| `Jenkinsfile` | Pipeline de la infraestructura: `terraform validate`, validador y Semgrep |

## Requisitos

- Docker Desktop en ejecución
- Terraform 1.9 o superior (`winget install --id Hashicorp.Terraform -e`)
- Si estaba levantado el despliegue de la unidad anterior, detenerlo antes, porque usa los
  mismos nombres de contenedor: `docker compose -f docker-compose.despliegue.yml down`

## Despliegue

```powershell
cd infra\terraform
copy terraform.tfvars.example terraform.tfvars   # escribir las contraseñas (12 caracteres o más)
cd ..\..
powershell -ExecutionPolicy Bypass -File .\infra\scripts\desplegar.ps1
```

El script construye `gestor-db:1.0`, `gestor-api:1.0` y `gestor-cliente:1.0`, ejecuta
`terraform init` y `terraform apply`, y muestra la URL pública. Paso a paso:

```powershell
docker build -t gestor-db:1.0 database
docker build -t gestor-api:1.0 Ejercicio5MyAPIGestor
docker build -t gestor-cliente:1.0 Ejercicio5Cliente
cd infra\terraform
terraform init
terraform validate
terraform plan -out plan.tfplan
terraform apply plan.tfplan
terraform output
docker logs gestor-tunel
```

Al reconstruir una imagen propia cambia su identificador y el siguiente `terraform apply`
recrea solo ese contenedor. `terraform destroy` elimina contenedores, redes y volúmenes.

## Contenedores y puertos

| Contenedor | Función | Puerto en el equipo |
|---|---|---|
| gestor-db | MariaDB 10.11 con migraciones Flyway | 127.0.0.1:3308 |
| gestor-api | API REST (Spring Boot); métricas en 9081 | 127.0.0.1:8091 |
| gestor-cliente | Cliente web (Thymeleaf); métricas en 9082 | 8092 |
| gestor-tunel | Túnel de Cloudflare hacia gestor-cliente | sin puerto |
| prometheus | Recolección de métricas y evaluación de alertas | 127.0.0.1:9090 |
| node-exporter | Métricas del servidor (CPU, memoria, disco, red) | sin puerto |
| blackbox-exporter | Sondeos HTTP y TCP | sin puerto |
| grafana | Tablero "Gestor de Proyectos - Operación" | 127.0.0.1:3000 |

Solo el cliente web se publica a internet, y únicamente a través del túnel. La API, la base
de datos y el monitoreo escuchan en 127.0.0.1. Con `publicar_ci = true` se crean además
`gestor-tunel-jenkins` y `gestor-tunel-sonar` para Jenkins (8080) y SonarQube (9000).

## Operación

- URL pública: `docker logs gestor-tunel`. Cambia cada vez que el contenedor se reinicia.
- Los contenedores tienen `restart = unless-stopped`: al encender el equipo y abrir Docker
  Desktop vuelven solos. El equipo debe estar encendido para que la URL responda.
- Registros: `powershell -ExecutionPolicy Bypass -File .\infra\scripts\exportar-logs.ps1`
  genera `evidencias\logs_<fecha>.txt` con estado, consumo y registros de cada contenedor.
- Recargar Prometheus tras editar reglas: `terraform apply` vuelve a subir los archivos.

## Prueba de carga

```powershell
docker run --rm -i -p 5665:5665 -v "${PWD}\infra\k6:/k6" -e BASE_URL=https://<tunel>.trycloudflare.com `
  -e K6_WEB_DASHBOARD=true -e K6_WEB_DASHBOARD_EXPORT=/k6/resultados/reporte-k6.html `
  grafana/k6:1.8.3 run --summary-export=/k6/resultados/resumen-k6.json /k6/prueba-carga.js
```

Para medir sin el túnel se usa `BASE_URL=http://host.docker.internal:8092`.
