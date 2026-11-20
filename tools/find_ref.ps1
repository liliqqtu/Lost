$bytes = [System.IO.File]::ReadAllBytes('E:\FFB\FEBuilderGBA.exe')
$asm = [System.Reflection.Assembly]::Load($bytes)
foreach ($t in $asm.GetTypes()) {
    foreach ($m in $t.GetMethods([System.Reflection.BindingFlags]'Static,Instance,Public,NonPublic')) {
        try {
            $body = $m.GetMethodBody()
            # 可以直接搜索字符串
        } catch {}
    }
}
# 或者直接扫描字符串常数
$strBytes = [System.Text.Encoding]::Unicode.GetBytes("item_anime_effect")
$idx = 0
# 用更简单的搜索
$asm.GetTypes() | Where-Object { $_.Name -like '*ItemAnime*' -or $_.Name -like '*Magic*' } | Select-Object Name
