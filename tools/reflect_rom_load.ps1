# 列出 FEBuilder ROM 类型的加载方法、参数和返回类型。

$bytes = [System.IO.File]::ReadAllBytes('E:\FFB\FEBuilderGBA.exe')
$asm = [System.Reflection.Assembly]::Load($bytes)
$romType = $asm.GetType('FEBuilderGBA.ROM')
$romType.GetMethods([System.Reflection.BindingFlags]'Instance,Public,NonPublic') | Where-Object { $_.Name -like '*Load*' } | ForEach-Object {
    $p = ($_.GetParameters() | ForEach-Object { "$($_.ParameterType.Name) $($_.Name)" }) -join ", "
    Write-Output "$($_.ReturnType.Name) $($_.Name)($p)"
}
