# 列出 FEBuilder Program 类定义的静态方法，供本地导入导出工具查找入口。

$bytes = [System.IO.File]::ReadAllBytes('E:\FFB\FEBuilderGBA.exe')
$asm = [System.Reflection.Assembly]::Load($bytes)
$program = $asm.GetType('FEBuilderGBA.Program')
$program.GetMethods([System.Reflection.BindingFlags]'Static,Public,NonPublic') | Select-Object Name, ReturnType | Format-Table -AutoSize
