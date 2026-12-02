<#
  Exporta a evidencias\ el estado, el consumo y los registros recientes de los contenedores.
  Uso, desde la raiz del repositorio:
    powershell -ExecutionPolicy Bypass -File .\infra\scripts\exportar-logs.ps1 [-Periodo 3h]
#>
param([string]$Periodo = "3h")

$raiz = (Resolve-Path "$PSScriptRoot\..\..").Path
New-Item -ItemType Directory -Force "$raiz\evidencias" | Out-Null
$salida = "$raiz\evidencias\logs_$(Get-Date -Format yyyyMMdd_HHmm).txt"
$contenedores = "gestor-db", "gestor-api", "gestor-cliente", "gestor-tunel",
                "prometheus", "node-exporter", "blackbox-exporter", "grafana"

& {
    "Registros del Gestor de Proyectos - $(Get-Date -Format s) - ultimos $Periodo"
    ""
    "== Estado de los contenedores"
    docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"
    ""
    "== Uso de recursos por contenedor"
    docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.MemPerc}}"
    foreach ($c in $contenedores) {
        ""
        "== Registros de $c"
        cmd /c "docker logs --timestamps --since $Periodo $c 2>&1"
    }
} | Out-File -Encoding utf8 $salida

Write-Host "Registros exportados en $salida ($((Get-Content $salida).Count) lineas)"
