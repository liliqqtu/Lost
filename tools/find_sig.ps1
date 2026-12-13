# 从本地 FEBuilder 程序列出 LoadROM 相关方法的签名，供工具脚本核对参数。

$bytes = [System.IO.File]::ReadAllBytes('E:\FFB\FEBuilderGBA.exe')
$asm = [System.Reflection.Assembly]::Load($bytes)
$program = $asm.GetType('FEBuilderGBA.Program')
$program.GetMethods([System.Reflection.BindingFlags]'Static,Public,NonPublic') | Where-Object { $_.Name -like '*LoadROM*' } | ForEach-Object {
    $params = ($_.GetParameters() | ForEach-Object { "$($_.ParameterType.Name) $($_.Name)" }) -join ", "
    Write-Output "$($_.ReturnType.Name) $($_.Name)($params)"
}
