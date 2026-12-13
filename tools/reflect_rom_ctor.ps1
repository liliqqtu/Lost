# 列出 FEBuilder ROM 类型构造器的参数。

$bytes = [System.IO.File]::ReadAllBytes('E:\FFB\FEBuilderGBA.exe')
$asm = [System.Reflection.Assembly]::Load($bytes)
$romType = $asm.GetType('FEBuilderGBA.ROM')
$romType.GetConstructors() | ForEach-Object {
    $p = ($_.GetParameters() | ForEach-Object { "$($_.ParameterType.Name) $($_.Name)" }) -join ", "
    Write-Output "ROM($p)"
}
