$bytes = [System.IO.File]::ReadAllBytes('E:\FFB\FEBuilderGBA.exe')
$asm = [System.Reflection.Assembly]::Load($bytes)
$program = $asm.GetType('FEBuilderGBA.Program')
$rom = $asm.GetType('FEBuilderGBA.ROM')
# 查找 Program.ROM 属性或者初始化方法
$program.GetFields([System.Reflection.BindingFlags]'Static,Public,NonPublic') | Select-Object Name, FieldType
