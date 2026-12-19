$ErrorActionPreference = "Stop"

$baseName = "goodluckos_ga36mb_a33_gecko_panel1.img"
$gzipName = "$baseName.gz"
$gzipPath = Join-Path $PSScriptRoot $gzipName
$gzipHashPath = Join-Path $PSScriptRoot "$gzipName.sha256"
$imagePath = Join-Path $PSScriptRoot $baseName
$imageHashPath = Join-Path $PSScriptRoot "$baseName.sha256"
$tempPath = "$imagePath.partial"

try {
    foreach ($required in @($gzipPath, $gzipHashPath, $imageHashPath)) {
        if (-not (Test-Path -LiteralPath $required -PathType Leaf)) {
            throw "Arquivo obrigatório não encontrado: $required"
        }
    }

    $expectedGzipHash = ((Get-Content -LiteralPath $gzipHashPath -Raw).Trim() -split '\s+')[0].ToLowerInvariant()
    $actualGzipHash = (Get-FileHash -LiteralPath $gzipPath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actualGzipHash -ne $expectedGzipHash) {
        throw "Checksum do arquivo compactado não confere. Não grave este arquivo no cartão."
    }

    $expectedImageHash = ((Get-Content -LiteralPath $imageHashPath -Raw).Trim() -split '\s+')[0].ToLowerInvariant()

    if (Test-Path -LiteralPath $tempPath) {
        Remove-Item -LiteralPath $tempPath -Force
    }

    $sourceStream = $null
    $destinationStream = $null
    $gzipStream = $null
    try {
        $sourceStream = [System.IO.File]::OpenRead($gzipPath)
        $destinationStream = [System.IO.File]::Create($tempPath)
        $gzipStream = [System.IO.Compression.GZipStream]::new(
            $sourceStream,
            [System.IO.Compression.CompressionMode]::Decompress
        )
        $gzipStream.CopyTo($destinationStream)
    }
    finally {
        if ($null -ne $gzipStream) { $gzipStream.Dispose() }
        if ($null -ne $destinationStream) { $destinationStream.Dispose() }
        if ($null -ne $sourceStream) { $sourceStream.Dispose() }
    }

    $actualImageHash = (Get-FileHash -LiteralPath $tempPath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actualImageHash -ne $expectedImageHash) {
        Remove-Item -LiteralPath $tempPath -Force
        throw "Checksum da imagem extraída não confere. O arquivo temporário foi descartado."
    }

    if (Test-Path -LiteralPath $imagePath) {
        Remove-Item -LiteralPath $imagePath -Force
    }
    Move-Item -LiteralPath $tempPath -Destination $imagePath

    Write-Host ""
    Write-Host "Imagem extraída e verificada com sucesso:" -ForegroundColor Green
    Write-Host $imagePath
    Write-Host "SHA-256: $actualImageHash"
    Write-Host ""
    Write-Host "Agora grave o arquivo .img no microSD de TESTE usando balenaEtcher ou Rufus."
}
catch {
    if (Test-Path -LiteralPath $tempPath) {
        Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue
    }
    Write-Host ""
    Write-Host "ERRO: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
