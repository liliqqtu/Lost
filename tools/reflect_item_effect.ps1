# 列出 FEBuilder 道具效果指针表单的方法和返回类型。

Set-Location "E:\FFB"
$bytes = [System.IO.File]::ReadAllBytes('E:\FFB\FEBuilderGBA.exe')
$asm = [System.Reflection.Assembly]::Load($bytes)
$t = $asm.GetType('FEBuilderGBA.ItemEffectPointerForm')
$t.GetMethods([System.Reflection.BindingFlags]'Static,Instance,Public,NonPublic') | Select-Object Name, ReturnType | Format-Table -AutoSize
