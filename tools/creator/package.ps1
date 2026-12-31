# Build from the same Python environment as the content tools.
$ErrorActionPreference = 'Stop'
Push-Location (Resolve-Path "$PSScriptRoot\..\..")
try {
    $work = Join-Path $env:TEMP "LostCreator-build"
    python -m PyInstaller --noconfirm --noupx --onefile --windowed --name LostCreator `
        --paths . --collect-all jsonschema_specifications --hidden-import tools.content.semantic `
        --add-data "$PSScriptRoot\web;web" --distpath game --workpath "$work\work" `
        --specpath "$work" tools/creator/app.py
    if ($LASTEXITCODE) { throw "LostCreator build failed" }
} finally {
    Pop-Location
}
