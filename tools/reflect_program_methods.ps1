$bytes = [System.IO.File]::ReadAllBytes('E:\FFB\FEBuilderGBA.exe')
$asm = [System.Reflection.Assembly]::Load($bytes)
$program = $asm.GetType('FEBuilderGBA.Program')
$program.GetMethods([System.Reflection.BindingFlags]'Static,Public,NonPublic') | Select-Object Name, ReturnType | Format-Table -AutoSize
