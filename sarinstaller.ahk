#Requires AutoHotkey v2.0
#SingleInstance Force

sarDllUrl := "https://github.com/p2sr/SourceAutoRecord/releases/latest/download/sar.dll"
sarPdbUrl := "https://github.com/p2sr/SourceAutoRecord/releases/latest/download/sar.pdb"
srconfigsApiUrl := "https://api.github.com/repos/p2sr/srconfigs/releases/latest"

firstAnswer := MsgBox(
    "Этот установщик скачает последние версии SAR и srconfigs для Portal 2.`n`nНажмите OK, чтобы продолжить.",
    "SAR Installer",
    "OKCancel"
)

if firstAnswer != "OK" {
    ExitApp
}

portalDir := GetArgValue("--portal")

if portalDir = "" {
    portalDir := FindPortal2Dir()
}

if portalDir != "" {
    answer := MsgBox(
        "Папка Portal 2 найдена:`n`n" portalDir "`n`nУстановить туда?",
        "SAR Installer",
        "YesNoCancel"
    )

    if answer = "Yes" {
        ; установка продолжается
    }
    else if answer = "No" {
        portalDir := ""
    }
    else {
        ExitApp
    }
}

if portalDir = "" {
    manualAnswer := MsgBox(
        "Автоматически найти Portal 2 не получилось.`n`nНажмите OK, чтобы выбрать папку вручную.",
        "SAR Installer",
        "OKCancel"
    )

    if manualAnswer != "OK" {
        ExitApp
    }

    portalDir := DirSelect("", 0, "Выберите папку Portal 2")

    if portalDir = "" {
        ExitApp
    }
}

if !IsPortal2Dir(portalDir) {
    MsgBox "Это не похоже на папку Portal 2.`n`nНужно выбрать папку, внутри которой есть:`nportal2\cfg`n`nОбычно это:`nSteam\steamapps\common\Portal 2"
    ExitApp
}

; Проверяем доступ. Если Windows не даёт писать - установщик сам запросит админа.
if !CanWriteToPortal2(portalDir) {
    if !A_IsAdmin {
        RelaunchAsAdmin(portalDir)
    } else {
        MsgBox "Даже с правами администратора нет доступа к папке:`n`n" portalDir "`n`nЗакройте Portal 2, Steam и попробуйте снова."
        ExitApp
    }
}

installAnswer := MsgBox(
    "Начинаю установку.`n`nSAR будет обновлён.`nsrconfigs будут добавлены без замены существующих файлов.",
    "SAR Installer",
    "OKCancel"
)

if installAnswer != "OK" {
    ExitApp
}

tmpDir := A_Temp "\SAR_Installer_" A_Now
DirCreate tmpDir

try {
    ; SAR всегда заменяем
    DownloadFile(sarDllUrl, portalDir "\sar.dll", true)

    ; sar.pdb не заменяем, если уже есть
    try {
        DownloadFile(sarPdbUrl, portalDir "\sar.pdb", false)
    }

    json := HttpGetText(srconfigsApiUrl)

    if RegExMatch(json, 'i)"browser_download_url"\s*:\s*"([^"]*srconfigs[^"]*\.zip)"', &match) {
        srconfigsZipUrl := StrReplace(match[1], "\/", "/")
    }
    else if RegExMatch(json, '"zipball_url"\s*:\s*"([^"]+)"', &match) {
        srconfigsZipUrl := StrReplace(match[1], "\/", "/")
    }
    else {
        throw Error("Не удалось найти ZIP-файл srconfigs в последнем релизе.")
    }

    zipFile := tmpDir "\srconfigs.zip"

    DownloadFile(srconfigsZipUrl, zipFile, true)

    extractDir := tmpDir "\srconfigs"
    DirCreate extractDir

    Unzip(zipFile, extractDir)

    configRoot := FindConfigRoot(extractDir)

    stats := CopyFolderContentsNoOverwrite(configRoot, portalDir "\portal2\cfg")

    MsgBox "Готово!`n`nSAR обновлён:`n" portalDir "\sar.dll"
        . "`n`nsrconfigs установлены сюда:`n" portalDir "\portal2\cfg"
        . "`n`nНовых файлов добавлено: " stats[1]
        . "`nУже существующих файлов пропущено: " stats[2]
        . "`n`nВ игре открой консоль и введи:`nplugin_load sar"
}
catch as e {
    MsgBox "Ошибка установки:`n`n" e.Message
}
finally {
    try DirDelete tmpDir, true
}

ExitApp


GetArgValue(name) {
    for index, arg in A_Args {
        if arg = name && index < A_Args.Length {
            return A_Args[index + 1]
        }
    }

    return ""
}


RelaunchAsAdmin(portalDir) {
    answer := MsgBox(
        "Windows не даёт записать файлы в папку Portal 2:`n`n" portalDir "`n`nУстановщик сейчас сам запросит разрешение администратора.",
        "Нужен доступ к папке Portal 2",
        "OKCancel"
    )

    if answer != "OK" {
        ExitApp
    }

    if A_IsCompiled {
        cmd := '*RunAs "' A_ScriptFullPath '" --portal "' portalDir '"'
    } else {
        cmd := '*RunAs "' A_AhkPath '" "' A_ScriptFullPath '" --portal "' portalDir '"'
    }

    try {
        Run cmd
    }
    catch as e {
        MsgBox "Не удалось запросить права администратора.`n`n" e.Message
    }

    ExitApp
}


CanWriteToPortal2(portalDir) {
    testFile1 := portalDir "\sar_installer_write_test.tmp"
    testFile2 := portalDir "\portal2\cfg\sar_installer_write_test.tmp"

    try {
        FileAppend "test", testFile1
        FileDelete testFile1

        FileAppend "test", testFile2
        FileDelete testFile2

        return true
    }
    catch {
        try FileDelete testFile1
        try FileDelete testFile2
        return false
    }
}


FindPortal2Dir() {
    candidates := []

    steamLibraries := GetSteamLibraries()

    for _, libraryPath in steamLibraries {
        AddCandidate(candidates, libraryPath "\steamapps\common\Portal 2")
    }

    AddCandidate(candidates, "C:\Program Files (x86)\Steam\steamapps\common\Portal 2")
    AddCandidate(candidates, "C:\Program Files\Steam\steamapps\common\Portal 2")

    for _, letter in StrSplit("DEFGHIJKLMNOPQRSTUVWXYZ") {
        AddCandidate(candidates, letter ":\SteamLibrary\steamapps\common\Portal 2")
        AddCandidate(candidates, letter ":\Games\Steam\steamapps\common\Portal 2")
        AddCandidate(candidates, letter ":\Steam\steamapps\common\Portal 2")
    }

    for _, candidate in candidates {
        if IsPortal2Dir(candidate) {
            return candidate
        }
    }

    return ""
}


GetSteamLibraries() {
    libraries := []
    steamPath := ""

    try steamPath := RegRead("HKEY_CURRENT_USER\Software\Valve\Steam", "SteamPath")
    if steamPath != "" {
        steamPath := StrReplace(steamPath, "/", "\")
        AddCandidate(libraries, steamPath)
    }

    try steamPath := RegRead("HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Valve\Steam", "InstallPath")
    if steamPath != "" {
        steamPath := StrReplace(steamPath, "/", "\")
        AddCandidate(libraries, steamPath)
    }

    try steamPath := RegRead("HKEY_LOCAL_MACHINE\SOFTWARE\Valve\Steam", "InstallPath")
    if steamPath != "" {
        steamPath := StrReplace(steamPath, "/", "\")
        AddCandidate(libraries, steamPath)
    }

    currentLibraries := libraries.Clone()

    for _, baseSteamPath in currentLibraries {
        libraryFile := baseSteamPath "\steamapps\libraryfolders.vdf"
        AddSteamLibrariesFromFile(libraryFile, libraries)
    }

    return libraries
}


AddSteamLibrariesFromFile(libraryFile, libraries) {
    if !FileExist(libraryFile) {
        return
    }

    text := FileRead(libraryFile, "UTF-8")

    pos := 1
    while RegExMatch(text, '"path"\s+"([^"]+)"', &match, pos) {
        libPath := StrReplace(match[1], "\\", "\")
        libPath := StrReplace(libPath, "/", "\")
        AddCandidate(libraries, libPath)
        pos += StrLen(match[0])
    }

    pos := 1
    while RegExMatch(text, 'm)^\s*"\d+"\s+"([^"]+)"', &match, pos) {
        libPath := StrReplace(match[1], "\\", "\")
        libPath := StrReplace(libPath, "/", "\")
        AddCandidate(libraries, libPath)
        pos += StrLen(match[0])
    }
}


AddCandidate(arr, value) {
    if value = "" {
        return
    }

    value := RTrim(value, "\/")

    for _, existing in arr {
        if StrLower(existing) = StrLower(value) {
            return
        }
    }

    arr.Push(value)
}


IsPortal2Dir(dir) {
    return DirExist(dir)
        && DirExist(dir "\portal2")
        && DirExist(dir "\portal2\cfg")
}


DownloadFile(url, outputPath, overwrite := true) {
    if FileExist(outputPath) && !overwrite {
        return false
    }

    tmpOutput := A_Temp "\sar_installer_download_" A_TickCount ".tmp"

    http := ComObject("WinHttp.WinHttpRequest.5.1")
    http.Open("GET", url, false)
    http.SetRequestHeader("User-Agent", "SAR Installer")
    http.Send()

    if http.Status < 200 || http.Status >= 300 {
        throw Error("Не удалось скачать файл.`nURL: " url "`nHTTP: " http.Status)
    }

    stream := ComObject("ADODB.Stream")
    stream.Type := 1
    stream.Open()
    stream.Write(http.ResponseBody)
    stream.SaveToFile(tmpOutput, 2)
    stream.Close()

    if FileExist(outputPath) && overwrite {
        try FileDelete outputPath
    }

    try {
        FileMove tmpOutput, outputPath, true
    }
    catch {
        throw Error("Нет доступа к файлу:`n" outputPath "`n`nЗакрой Portal 2 и Steam, если они открыты.")
    }

    return true
}


HttpGetText(url) {
    http := ComObject("WinHttp.WinHttpRequest.5.1")
    http.Open("GET", url, false)
    http.SetRequestHeader("User-Agent", "SAR Installer")
    http.SetRequestHeader("Accept", "application/vnd.github+json")
    http.Send()

    if http.Status < 200 || http.Status >= 300 {
        throw Error("Не удалось получить данные с GitHub.`nURL: " url "`nHTTP: " http.Status)
    }

    return http.ResponseText
}


Unzip(zipFile, destDir) {
    shell := ComObject("Shell.Application")
    zip := shell.NameSpace(zipFile)
    dest := shell.NameSpace(destDir)

    if !zip || !dest {
        throw Error("Не удалось открыть ZIP-архив.")
    }

    dest.CopyHere(zip.Items, 16)

    Loop 60 {
        Sleep 250

        if HasAnyFiles(destDir) {
            Sleep 1000
            return
        }
    }

    throw Error("ZIP-архив не успел распаковаться.")
}


HasAnyFiles(folder) {
    Loop Files folder "\*", "FRD" {
        return true
    }

    return false
}


FindConfigRoot(baseDir) {
    if FileExist(baseDir "\autoexec.cfg") {
        return baseDir
    }

    Loop Files baseDir "\autoexec.cfg", "R" {
        return RegExReplace(A_LoopFileFullPath, "\\autoexec\.cfg$")
    }

    throw Error("Не найдена папка srconfigs с autoexec.cfg.")
}


CopyFolderContentsNoOverwrite(sourceDir, targetDir) {
    DirCreate targetDir

    copied := 0
    skipped := 0

    Loop Files sourceDir "\*", "FR" {
        relPath := SubStr(A_LoopFileFullPath, StrLen(sourceDir) + 2)
        targetPath := targetDir "\" relPath

        targetParent := RegExReplace(targetPath, "\\[^\\]+$")
        DirCreate targetParent

        if FileExist(targetPath) {
            skipped += 1
            continue
        }

        try {
            FileCopy A_LoopFileFullPath, targetPath, false
            copied += 1
        }
        catch {
            skipped += 1
        }
    }

    return [copied, skipped]
}