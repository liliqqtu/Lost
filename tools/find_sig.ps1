$bytes = [System.IO.File]::ReadAllBytes('E:\FFB\FEBuilderGBA.exe')
$asm = [System.Reflection.Assembly]::Load($bytes)
$program = $asm.GetType('FEBuilderGBA.Program')
$program.GetMethods([System.Reflection.BindingFlags]'Static,Public,NonPublic') | Where-Object { $_.Name -like '*LoadROM*' } | ForEach-Object {
    $params = ($_.GetParameters() | ForEach-Object { "$($_.ParameterType.Name) $($_.Name)" }) -join ", "
    Write-Output "$($_.ReturnType.Name) $($_.Name)($params)"
}
