<#
  Construye las imagenes propias del Gestor de Proyectos y aplica la infraestructura con Terraform.

  Uso, desde la raiz del repositorio:
    powershell -ExecutionPolicy Bypass -File .\infra\scripts\desplegar.ps1
  Opciones:
    -SinConstruir   solo aplica Terraform con las imagenes que ya existen
    -SoloPlan       construye y muestra el plan de Terraform sin aplicarlo
#>
param(
    [switch]$SinConstruir,
    [switch]$SoloPlan
)

$ErrorActionPreference = "Stop"
$raiz = (Resolve-Path "$PSScriptRoot\..\..").Path
$version = "1.0"

function Paso($texto) { Write-Host "`n== $texto" -ForegroundColor Cyan }
function Revisar($accion) { if ($LASTEXITCODE -ne 0) { throw "Fallo: $accion" } }

# Terraform instalado con winget puede faltar en el PATH de una terminal abierta antes de instalarlo
if (-not (Get-Command terraform -ErrorAction SilentlyContinue)) {
    $env:Path = [Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [Environment]::GetEnvironmentVariable("Path", "User")
}
if (-not (Get-Command terraform -ErrorAction SilentlyContinue)) {
    $exe = Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter terraform.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($exe) { $env:Path += ";$($exe.DirectoryName)" }
    else { throw "No se encontro Terraform. Instalalo con: winget install --id Hashicorp.Terraform -e" }
}

if (-not (Test-Path "$raiz\infra\terraform\terraform.tfvars")) {
    throw "Falta infra\terraform\terraform.tfvars. Copia terraform.tfvars.example y escribe las contrasenas."
}

if (-not $SinConstruir) {
    Paso "1/3 Construyendo las imagenes propias (etiqueta $version)"
    docker build -t "gestor-db:$version" "$raiz\database";                 Revisar "imagen gestor-db"
    docker build -t "gestor-api:$version" "$raiz\Ejercicio5MyAPIGestor";   Revisar "imagen gestor-api"
    docker build -t "gestor-cliente:$version" "$raiz\Ejercicio5Cliente";   Revisar "imagen gestor-cliente"
}

Paso "2/3 Infraestructura con Terraform"
Push-Location "$raiz\infra\terraform"
try {
    terraform init -input=false; Revisar "terraform init"
    if ($SoloPlan) {
        terraform plan -input=false; Revisar "terraform plan"
        return
    }
    terraform apply -input=false -auto-approve; Revisar "terraform apply"
}
finally {
    Pop-Location
}

Paso "3/3 Estado de los contenedores"
docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"

Start-Sleep -Seconds 5
$registro = cmd /c "docker logs gestor-tunel 2>&1"
$url = [regex]::Matches(($registro -join "`n"), "https://[a-z0-9-]+\.trycloudflare\.com") | Select-Object -Last 1
if ($url) {
    Write-Host "`nURL publica (HTTPS): $($url.Value)" -ForegroundColor Green
} else {
    Write-Host "`nLa URL publica aun no aparece; consultala con: docker logs gestor-tunel" -ForegroundColor Yellow
}
Write-Host "Cliente local: http://localhost:8092/login   Grafana: http://localhost:3000   Prometheus: http://localhost:9090"
