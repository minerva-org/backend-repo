<#
.SYNOPSIS
  Prueba de pico: lanza varias generaciones de quiz al mismo tiempo y mide
  cuánto tarda un quiz y cuánto espera el último.

.DESCRIPTION
  Usa el mismo camino que la aplicación: la API arma el currículo del grupo y
  el contexto RAG y crea la tarea en el AI-Service. Las tareas solo generan
  preguntas; no se guarda ningún quiz en la base de datos.

  Necesita el token de una sesión con permiso para generar quizzes en los
  grupos indicados (docente del grupo, director o administrador). Para
  obtenerlo: inicia sesión en la plataforma, abre las herramientas de
  desarrollador (F12) > Consola y ejecuta  sessionStorage.getItem('token')

  Si se interrumpe con Ctrl+C, las tareas pendientes se cancelan.

.EXAMPLE
  .\prueba-pico-quizzes.ps1 -GrupoId <id> -Cantidad 1
  Línea base: cuánto tarda un quiz solo.

.EXAMPLE
  .\prueba-pico-quizzes.ps1 -GrupoId <id1>,<id2>,<id3> -Cantidad 36
  Pico: 36 generaciones repartidas entre esos grupos.
#>
param(
    [Parameter(Mandatory = $true)]
    [string[]] $GrupoId,
    [int] $Cantidad = 36,
    [string] $Prompt = 'Genera un quiz de 10 preguntas',
    [string] $BaseUrl = 'http://localhost:8080',
    [int] $IntervaloSegundos = 3,
    [int] $LimiteMinutos = 90
)

$ErrorActionPreference = 'Stop'

$token = $env:MINERVA_TOKEN
if ([string]::IsNullOrWhiteSpace($token)) {
    $seguro = Read-Host -AsSecureString 'Pega el token de la sesión'
    $token = [Runtime.InteropServices.Marshal]::PtrToStringBSTR(
        [Runtime.InteropServices.Marshal]::SecureStringToBSTR($seguro))
}
$token = $token.Trim().Trim('"')
$headers = @{ Authorization = "Bearer $token" }

function Invoke-Minerva([string] $Metodo, [string] $Ruta, $Cuerpo) {
    $parametros = @{ Uri = "$BaseUrl$Ruta"; Method = $Metodo; Headers = $headers; TimeoutSec = 60 }
    if ($null -ne $Cuerpo) {
        $parametros.ContentType = 'application/json; charset=utf-8'
        $parametros.Body = [Text.Encoding]::UTF8.GetBytes(($Cuerpo | ConvertTo-Json -Depth 5))
    }
    Invoke-RestMethod @parametros
}

function Get-Segundos($Desde, $Hasta) {
    if ($null -eq $Desde -or $null -eq $Hasta) { return $null }
    [math]::Round(($Hasta - $Desde).TotalSeconds, 1)
}

$tareas = New-Object System.Collections.Generic.List[object]
$inicio = Get-Date
Write-Host "Lanzando $Cantidad generaciones en $($GrupoId.Count) grupo(s)..."

try {
    for ($i = 0; $i -lt $Cantidad; $i++) {
        $grupo = $GrupoId[$i % $GrupoId.Count]
        $tarea = [pscustomobject]@{
            Numero = $i + 1; Grupo = $grupo; TareaId = $null; Creada = Get-Date
            Procesando = $null; Fin = $null; Estado = 'SIN_CREAR'; Preguntas = 0; Detalle = ''
        }
        try {
            $respuesta = Invoke-Minerva 'Post' "/api/quizzes/generar/$grupo" @{ prompt = $Prompt }
            $tarea.TareaId = $respuesta.tareaId
            $tarea.Estado = 'EN_COLA'
        } catch {
            $tarea.Estado = 'ERROR'
            $tarea.Fin = Get-Date
            $tarea.Detalle = "No se pudo crear: $($_.Exception.Message)"
        }
        $tareas.Add($tarea)
    }
    $creadas = @($tareas | Where-Object { $_.TareaId }).Count
    Write-Host ("{0} tareas creadas en {1:N1} s." -f $creadas, ((Get-Date) - $inicio).TotalSeconds)
    if ($creadas -eq 0) {
        Write-Host ($tareas | Select-Object -First 1).Detalle
        return
    }

    $limite = $inicio.AddMinutes($LimiteMinutos)
    while ($true) {
        $pendientes = @($tareas | Where-Object { $_.TareaId -and -not $_.Fin })
        if ($pendientes.Count -eq 0) { break }
        if ((Get-Date) -gt $limite) {
            Write-Host "Se alcanzó el límite de $LimiteMinutos minutos."
            break
        }
        foreach ($tarea in $pendientes) {
            try {
                $estado = Invoke-Minerva 'Get' "/api/quizzes/tareas/$($tarea.TareaId)?grupoId=$($tarea.Grupo)" $null
            } catch {
                continue
            }
            $ahora = Get-Date
            if ($estado.estado -ne 'EN_COLA' -and $null -eq $tarea.Procesando) {
                $tarea.Procesando = $ahora
            }
            $tarea.Estado = $estado.estado
            if ($estado.estado -eq 'COMPLETADA' -or $estado.estado -eq 'ERROR') {
                $tarea.Fin = $ahora
                if ($null -ne $estado.resultado -and $null -ne $estado.resultado.questions) {
                    $tarea.Preguntas = @($estado.resultado.questions).Count
                }
                if ($estado.error) { $tarea.Detalle = $estado.error }
            }
        }
        $listas = @($tareas | Where-Object { $_.Fin }).Count
        $enProceso = @($tareas | Where-Object { $_.Procesando -and -not $_.Fin }).Count
        Write-Host ("[{0:mm\:ss}] terminadas {1}/{2} · generándose {3}" -f ((Get-Date) - $inicio), $listas, $tareas.Count, $enProceso)
        Start-Sleep -Seconds $IntervaloSegundos
    }
} finally {
    $sinTerminar = @($tareas | Where-Object { $_.TareaId -and -not $_.Fin })
    if ($sinTerminar.Count -gt 0) {
        Write-Host "Cancelando $($sinTerminar.Count) tarea(s) sin terminar..."
        foreach ($tarea in $sinTerminar) {
            try { Invoke-Minerva 'Delete' "/api/quizzes/tareas/$($tarea.TareaId)?grupoId=$($tarea.Grupo)" $null | Out-Null } catch { }
            $tarea.Estado = 'CANCELADA'
        }
    }
}

# El intervalo de consulta agrega hasta $IntervaloSegundos de error a cada medición.
$filas = @($tareas | ForEach-Object {
    [pscustomobject]@{
        '#'          = $_.Numero
        'Fila (s)'   = Get-Segundos $_.Creada $(if ($_.Procesando) { $_.Procesando } else { $_.Fin })
        'Quiz (s)'   = Get-Segundos $_.Procesando $_.Fin
        'Total (s)'  = Get-Segundos $_.Creada $_.Fin
        'Preguntas'  = $_.Preguntas
        'Estado'     = $_.Estado
        'Detalle'    = $_.Detalle
    }
})
$filas | Format-Table -AutoSize

$completadas = @($filas | Where-Object { $_.Estado -eq 'COMPLETADA' })
$csv = Join-Path (Get-Location) ("prueba-pico-{0:yyyyMMdd-HHmmss}.csv" -f $inicio)
$filas | Export-Csv -Path $csv -NoTypeInformation -Encoding UTF8

if ($completadas.Count -gt 0) {
    $quiz = @($completadas | ForEach-Object { $_.'Quiz (s)' } | Where-Object { $null -ne $_ } | Sort-Object)
    $mediana = $quiz[[math]::Floor(($quiz.Count - 1) / 2)]
    $ultimo = ($completadas | Measure-Object -Property 'Total (s)' -Maximum).Maximum
    Write-Host ''
    Write-Host ("Completadas:            {0} de {1}" -f $completadas.Count, $filas.Count)
    Write-Host ("Un quiz (mediana):      {0:N0} s ({1:N1} min)" -f $mediana, ($mediana / 60))
    Write-Host ("Un quiz (más lento):    {0:N0} s" -f $quiz[-1])
    Write-Host ("El último terminó a:    {0:N0} s ({1:N1} min)" -f $ultimo, ($ultimo / 60))
    Write-Host ("Rendimiento:            {0:N1} quizzes por minuto" -f ($completadas.Count / ($ultimo / 60)))
    Write-Host ("Preguntas por quiz:     {0:N1} en promedio" -f ($completadas | Measure-Object -Property Preguntas -Average).Average)
}
$errores = @($filas | Where-Object { $_.Estado -ne 'COMPLETADA' }).Count
if ($errores -gt 0) { Write-Host "Sin completar:          $errores (revisa la columna Detalle)" }
Write-Host "Resultados guardados en $csv"
