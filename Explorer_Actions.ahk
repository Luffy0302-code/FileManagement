#Requires AutoHotkey v2.0

FormatStorageSize(bytes, showBits := false) {
    if (showBits)
        return Round(bytes * 8) " b"

    units := ["B", "KB", "MB", "GB", "TB", "PB"]
    val := Float(bytes)
    idx := 1

    while (val >= 1000 && idx < units.Length) {
        val /= 1000.0
        idx++
    }
    return (idx = 1) ? Round(val) " " units[idx] : Round(val, 1) " " units[idx]
}

ShowDropDownMenu(BtnCtrl, TargetMenu) {
    BtnCtrl.Opt("BackgroundE5F3FF")
    BtnCtrl.Redraw()

    rc := Buffer(16, 0)
    DllCall("GetWindowRect", "Ptr", BtnCtrl.Hwnd, "Ptr", rc)

    pt := Buffer(8, 0)
    NumPut("Int", NumGet(rc, 0, "Int"), "Int", NumGet(rc, 12, "Int") + 2, pt)
    DllCall("ScreenToClient", "Ptr", MyGui.Hwnd, "Ptr", pt)

    TargetMenu.Show(NumGet(pt, 0, "Int"), NumGet(pt, 4, "Int"))

    BtnCtrl.Opt("BackgroundFFFFFF")
    BtnCtrl.Redraw()
}

LoadEmbeddedHIcon(ResID, Size := 16) {
    if !ResID
        return 0
    hMod := DllCall("GetModuleHandleW", "Ptr", 0, "UPtr")
    return DllCall("LoadImageW", "UPtr", hMod, "UPtr", Integer(ResID), "UInt", 1, "Int", Size, "Int", Size, "UInt", 0, "UPtr")
}

LoadCustomIcon(TargetIL, CustomPath, FallbackDll, FallbackIdx, ResID := 0) {
    if (A_IsCompiled && ResID) {
        hIcon := LoadEmbeddedHIcon(ResID, 16)
        if (hIcon) {
            newIdx := DllCall("Comctl32\ImageList_ReplaceIcon", "Ptr", TargetIL, "Int", -1, "Ptr", hIcon, "Int")
            DllCall("DestroyIcon", "Ptr", hIcon)
            if (newIdx >= 0)
                return newIdx + 1
        }
    }
    return FileExist(CustomPath) ? IL_Add(TargetIL, CustomPath, 1) : IL_Add(TargetIL, FallbackDll, FallbackIdx)
}

GetFileIconIndex(filePath, ext) {
    if (ext = "ico" || ext = "lnk")
        return ExtractFileIcon(filePath)
    if (ext != "" && ExtIconMap.Has(ext))
        return ExtIconMap[ext]
    if (ext = "")
        return OtherIconIdx
    appIconIdx := GetAssociatedAppIcon(filePath, ext)
    ExtIconMap[ext] := appIconIdx
    return appIconIdx
}

GetAssociatedAppIcon(filePath, ext) {
    hasApp := false
    try {
        progId := RegRead("HKEY_CLASSES_ROOT\." ext)
        if (progId != "" && RegRead("HKEY_CLASSES_ROOT\" progId "\shell\open\command", , "") != "")
            hasApp := true
    }
    try {
        if (RegRead("HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\." ext "\UserChoice", "ProgId") != "")
            hasApp := true
    }
    return hasApp ? ExtractFileIcon(filePath) : OtherIconIdx
}

ExtractFileIcon(filePath) {
    sfiSize := A_PtrSize + 8 + (260 * 2) + (80 * 2)
    sfi := Buffer(sfiSize, 0)
    if DllCall("Shell32\SHGetFileInfoW", "Str", filePath, "UInt", 0, "Ptr", sfi, "UInt", sfiSize, "UInt", 0x101, "UPtr") {
        hIcon := NumGet(sfi, 0, "Ptr")
        if (hIcon) {
            newIdx := DllCall("Comctl32\ImageList_ReplaceIcon", "Ptr", ImgList, "Int", -1, "Ptr", hIcon, "Int")
            DllCall("DestroyIcon", "Ptr", hIcon)
            if (newIdx >= 0)
                return newIdx + 1
        }
    }
    return OtherIconIdx
}

SetRotatedButtonIcon(BtnCtrl, IconPath, Angle, FallbackText := "", IconSize := 16, ResID := 0) {
    hSrcIcon := 0
    if (A_IsCompiled && ResID)
        hSrcIcon := LoadEmbeddedHIcon(ResID, IconSize)
    else if FileExist(IconPath)
        hSrcIcon := LoadPicture(IconPath, "w" IconSize " h" IconSize " Icon1", &imgType)

    if !hSrcIcon {
        BtnCtrl.Text := FallbackText
        return
    }

    try {
        si := Buffer(24, 0)
        NumPut("UInt", 1, si, 0)
        DllCall("gdiplus\GdiplusStartup", "Ptr*", &pToken := 0, "Ptr", si, "Ptr", 0)

        DllCall("gdiplus\GdipCreateBitmapFromHICON", "Ptr", hSrcIcon, "Ptr*", &pBitmap := 0)
        DllCall("DestroyIcon", "Ptr", hSrcIcon)

        flipType := (Angle = 180) ? 2 : (Angle = 270) ? 3 : 0
        if (flipType != 0)
            DllCall("gdiplus\GdipImageRotateFlip", "Ptr", pBitmap, "Int", flipType)

        DllCall("gdiplus\GdipCreateHICONFromBitmap", "Ptr", pBitmap, "Ptr*", &hOutIcon := 0)
        BtnCtrl.Opt("+0x40")
        BtnCtrl.Text := ""
        SendMessage(0x00F7, 1, hOutIcon, BtnCtrl.Hwnd)

        DllCall("gdiplus\GdipDisposeImage", "Ptr", pBitmap)
        DllCall("gdiplus\GdiplusShutdown", "Ptr", pToken)
    } catch {
        BtnCtrl.Text := FallbackText
    }
}

ShowTreeContextMenu(TV, Item, IsRightClick, X, Y) {
    global SelectedTreePath
    if !Item
        return

    TV.Modify(Item, "Select")
    SelectedTreePath := GetTreeItemPath(TV, Item)
    if (SelectedTreePath = "This PC")
        return

    isDrive := (TV.GetParent(Item) = ThisPC_ID)
    if (isDrive) {
        dType := DriveGetType(SelectedTreePath)
        (dType = "CDROM" || dType = "Removable") ? TreeCtxMenu.Enable("Eject") : TreeCtxMenu.Disable("Eject")
        (StrUpper(SubStr(SelectedTreePath, 1, 2)) != "C:") ? TreeCtxMenu.Enable("Format...") : TreeCtxMenu.Disable("Format...")
        TreeCtxMenu.Enable("Disk Cleanup")
    } else {
        TreeCtxMenu.Disable("Eject")
        TreeCtxMenu.Disable("Format...")
        TreeCtxMenu.Disable("Disk Cleanup")
    }
    TreeCtxMenu.Show(X, Y)
}

EjectSelectedDrive(*) {
    driveLetter := SubStr(SelectedTreePath, 1, 2)
    if (driveLetter = "")
        return
    try {
        if (DriveGetType(driveLetter "\") = "CDROM") {
            DriveEject(driveLetter)
        } else {
            shellApp := ComObject("Shell.Application")
            shellApp.Namespace(17).ParseName(driveLetter "\").InvokeVerb("Eject")
        }
    } catch as err {
        MsgBox("Could not eject " driveLetter ": " err.Message, "Eject Failed", "Icon!")
    }
}

FormatSelectedDrive(*) {
    driveLetter := SubStr(SelectedTreePath, 1, 1)
    if (driveLetter != "") {
        driveNum := Ord(StrUpper(driveLetter)) - Ord("A")
        DllCall("shell32\SHFormatDrive", "Ptr", MyGui.Hwnd, "UInt", driveNum, "UInt", 0xFFFF, "UInt", 0)
    }
}

CleanSelectedDrive(*) {
    driveLetter := SubStr(SelectedTreePath, 1, 1)
    if (driveLetter != "")
        try Run("cleanmgr.exe /d " driveLetter)
}

ShowContextMenu(LV, Item, IsRightClick, X, Y) {
    hasItem := (Item > 0)
    isFolder := false
    isRunnable := false

    if (hasItem) {
        LV.Modify(Item, "Select Focus")
        itemName := LV.GetText(Item, 1)
        isFolder := (LV.GetText(Item, 2) = "Folder")
        if (!isFolder) {
            SplitPath(itemName, , , &ext)
            if (StrLower(ext) ~= "^(exe|bat|cmd|msi|ps1|vbs|msc|lnk)$")
                isRunnable := true
        }
    } else {
        LV.Modify(0, "-Select")
    }

    for menuName in ["Open", "Send to", "Cut", "Copy", "Create shortcut", "Delete", "Rename"] {
        try hasItem ? CtxMenu.Enable(menuName) : CtxMenu.Disable(menuName)
    }
    try isRunnable ? CtxMenu.Enable("Run as administrator") : CtxMenu.Disable("Run as administrator")
    try (hasItem && !isFolder) ? CtxMenu.Enable("Open with...") : CtxMenu.Disable("Open with...")

    CtxMenu.Enable("Properties")
    (ClipboardFile != "" && FileExist(ClipboardFile)) ? CtxMenu.Enable("Paste") : CtxMenu.Disable("Paste")
    CtxMenu.Show(X, Y)
}
OnItemDoubleClick(LV, RowNumber) {
    if !RowNumber
        return
    itemName := LV.GetText(RowNumber, 1)
    itemType := LV.GetText(RowNumber, 2)
    targetPath := RTrim(CurrentDir, "\") "\" itemName
    (itemType = "Folder") ? LoadDirectory(targetPath, true) : Run(targetPath)
}

GetSelectedFullPath() {
    row := FileList.GetNext()
    return row ? RTrim(CurrentDir, "\") "\" FileList.GetText(row, 1) : ""
}

RunAsAdmin(*) {
    path := GetSelectedFullPath()
    if (path != "")
        try Run('*RunAs "' path '"')
}

OpenWithDialog(*) {
    path := GetSelectedFullPath()
    if (path != "")
        try Run('rundll32.exe shell32.dll,OpenAs_RunDLL ' path)
}

StageClipboard(mode) {
    global ClipboardFile, ClipboardAction
    path := GetSelectedFullPath()
    if (path != "") {
        ClipboardFile := path
        ClipboardAction := mode
    }
}

PasteClipboard(*) {
    global ClipboardFile, ClipboardAction
    if (ClipboardFile = "" || !FileExist(ClipboardFile))
        return
    SplitPath(ClipboardFile, &fileName)
    destPath := RTrim(CurrentDir, "\") "\" fileName
    isDir := InStr(FileExist(ClipboardFile), "D")
    try {
        if (ClipboardAction = "Cut") {
            isDir ? DirMove(ClipboardFile, destPath) : FileMove(ClipboardFile, destPath)
            ClipboardFile := "", ClipboardAction := ""
        } else {
            isDir ? DirCopy(ClipboardFile, destPath) : FileCopy(ClipboardFile, destPath)
        }
        LoadDirectory(CurrentDir, false)
    } catch as err {
        MsgBox("Paste failed: " err.Message)
    }
}

CopySelectedPath(*) {
    path := GetSelectedFullPath()
    A_Clipboard := (path != "") ? '"' path '"' : '"' CurrentDir '"'
}

CreateLocalShortcut(*) {
    path := GetSelectedFullPath()
    if (path = "")
        return
    SplitPath(path, , , , &nameNoExt)
    try {
        FileCreateShortcut(path, RTrim(CurrentDir, "\") "\" nameNoExt " - Shortcut.lnk")
        LoadDirectory(CurrentDir, false)
    }
}

SendToDesktopShortcut(*) {
    path := GetSelectedFullPath()
    if (path != "") {
        SplitPath(path, , , , &nameNoExt)
        try FileCreateShortcut(path, A_Desktop "\" nameNoExt ".lnk")
    }
}

SendToDocuments(*) {
    path := GetSelectedFullPath()
    if (path != "") {
        SplitPath(path, &fileName)
        try InStr(FileExist(path), "D") ? DirCopy(path, A_MyDocuments "\" fileName) : FileCopy(path, A_MyDocuments "\" fileName)
    }
}

SendToZip(*) {
    path := GetSelectedFullPath()
    if (path = "")
        return
    SplitPath(path, , , , &nameNoExt)
    zipPath := RTrim(CurrentDir, "\") "\" nameNoExt ".zip"
    try {
        psCmd := 'powershell -NoProfile -Command "Compress-Archive -LiteralPath ' "'" path "'" ' -DestinationPath ' "'" zipPath "'" ' -Force"'
        RunWait(psCmd, , "Hide")
        LoadDirectory(CurrentDir, false)
    }
}

CreateNewFolder(*) {
    baseDir := (CurrentDir != "" && CurrentDir != "This PC") ? RTrim(CurrentDir, "\") : "C:"
    defaultFullPath := baseDir "\New folder"

    ib := InputBox("Enter full path for the new folder:", "New Folder", "w440 h145", defaultFullPath)
    if (ib.Result = "OK" && Trim(ib.Value) != "") {
        fullPath := Trim(ib.Value)
        try {
            DirCreate(fullPath)
            SplitPath(fullPath, , &parentDir)
            if (parentDir != "" && DirExist(parentDir))
                LoadDirectory(parentDir, true)
            else
                LoadDirectory(CurrentDir, false)
        } catch as err {
            MsgBox("Could not create folder: " err.Message, "Error", "Icon!")
        }
    }
}

CreateNewTextFile(*) {
    baseDir := (CurrentDir != "" && CurrentDir != "This PC") ? RTrim(CurrentDir, "\") : "C:"
    defaultFullPath := baseDir "\New Text Document.txt"

    ib := InputBox("Enter full path for the new file:", "New Text Document", "w440 h145", defaultFullPath)
    if (ib.Result = "OK" && Trim(ib.Value) != "") {
        fullPath := Trim(ib.Value)
        try {
            SplitPath(fullPath, , &parentDir)
            if (parentDir != "" && !DirExist(parentDir))
                DirCreate(parentDir)

            FileAppend("", fullPath, "UTF-8")
            if (parentDir != "" && DirExist(parentDir))
                LoadDirectory(parentDir, true)
            else
                LoadDirectory(CurrentDir, false)
        } catch as err {
            MsgBox("Could not create file: " err.Message, "Error", "Icon!")
        }
    }
}

RenameSelected(*) {
    row := FileList.GetNext()
    if !row
        return
    oldName := FileList.GetText(row, 1), itemType := FileList.GetText(row, 2)
    oldPath := RTrim(CurrentDir, "\") "\" oldName
    ib := InputBox("Enter new name:", "Rename", "w300 h130", oldName)
    if (ib.Result = "OK" && Trim(ib.Value) != "" && ib.Value != oldName) {
        newPath := RTrim(CurrentDir, "\") "\" Trim(ib.Value)
        try {
            (itemType = "Folder") ? DirMove(oldPath, newPath) : FileMove(oldPath, newPath)
            LoadDirectory(CurrentDir, false)
        }
    }
}

DeleteSelected(*) {
    row := FileList.GetNext()
    if !row
        return
    targetPath := RTrim(GetSelectedFullPath(), "\")
    if MsgBox("Send '" FileList.GetText(row, 1) "' to the Recycle Bin?", "Confirm Delete", "YesNo Icon?") = "Yes" {
        try {
            FileRecycle(targetPath)
            LoadDirectory(CurrentDir, false)
        }
    }
}

ShowProperties(*) {
    path := GetSelectedFullPath()
    try Run('properties "' (path != "" ? path : CurrentDir) '"')
}

SetListViewMode(mode) {
    for item in ["Details", "List", "Small icons"]
        ViewSubMenu.Uncheck(item)
    FileList.Opt("+" mode)
    ViewSubMenu.Check(mode = "Report" ? "Details" : mode = "List" ? "List" : "Small icons")
}

SortByColumn(colIndex) {
    for idx, label in ["Name", "Type", "Size", "Date modified"]
        (idx = colIndex) ? SortSubMenu.Check(label) : SortSubMenu.Uncheck(label)
    FileList.ModifyCol(colIndex, "Sort")
}

SetSortOrder(direction) {
    SortSubMenu.Check(direction = "Sort" ? "Ascending" : "Descending")
    SortSubMenu.Check(direction = "Sort" ? "Descending" : "Ascending")
    col := 1
    for idx, label in ["Name", "Type", "Size", "Date modified"] {
        if (DllCall("GetMenuState", "Ptr", SortSubMenu.Handle, "UInt", idx - 1, "UInt", 0x400) & 0x8)
            col := idx
    }
    FileList.ModifyCol(col, direction)
}

ToggleGrid(*) {
    static gridOn := true
    gridOn := !gridOn
    FileList.Opt(gridOn ? "+Grid" : "-Grid")
    gridOn ? ViewSubMenu.Check("Show grid lines") : ViewSubMenu.Uncheck("Show grid lines")
}

OnGuiResize(GuiObj, MinMax, Width, Height) {
    if MinMax = -1
        return
    PathBox.Move(,, Width - 209)
    BtnGo.Move(Width - 55)
    FolderTree.Move(,,, Height - 72)
    FileList.Move(,, Width - 270, Height - 72)
}

ShowWindowsHelp(*) {
    static HelpGui := 0
    if (HelpGui && WinExist("ahk_id " HelpGui.Hwnd)) {
        WinActivate("ahk_id " HelpGui.Hwnd)
        return
    }

    HelpGui := Gui("+Owner" MyGui.Hwnd, "FileManagement Help")
    HelpGui.BackColor := "FFFFFF"
    HelpGui.SetFont("s9", "Segoe UI")

    hIco := 0
    if (A_IsCompiled)
        hIco := LoadEmbeddedHIcon(201, 16)
    else if FileExist(A_ScriptDir "\resources\Res101.ico")
        hIco := LoadPicture(A_ScriptDir "\resources\Res101.ico", "w16 h16 Icon1", &imgType)

    if (hIco)
        SendMessage(0x0080, 0, hIco, HelpGui.Hwnd)

    HelpGui.Add("Text", "x0 y0 w640 h34 BackgroundF0F0F0")
    HelpGui.SetFont("s10 Bold c003399", "Segoe UI")
    TopicHeader := HelpGui.Add("Text", "x210 y8 w420 h22 BackgroundF0F0F0", "Overview")

    HelpGui.SetFont("s9 Norm cBlack", "Segoe UI")
    HelpTree := HelpGui.Add("TreeView", "x8 y42 w190 h320")

    HelpGui.SetFont("s10 Norm c222222", "Segoe UI")
    HelpBody := HelpGui.Add("Edit", "x210 y42 w420 h320 ReadOnly -E0x200 BackgroundFFFFFF")

    Topics := Map(
        "Overview", "Welcome to FileManagement.`r`n`r`n"
            . "Click 'This PC' in the left tree to view all drives with visual storage bars, or expand any drive to browse folders.`r`n`r`n"
            . "Use the File, Home, Action, and View tabs below the address bar or press Alt+F, Alt+H, Alt+A, and Alt+V.",
        "Navigating Drives & Disks", "Drive & Disk Management:`r`n`r`n"
            . "• Empty Optical / Removable Drives: Clicking an empty CD/DVD or floppy drive alerts you if no disk is inserted.`r`n"
            . "• Right-Click a Drive (Left Pane): Eject removable media, open the native Windows Format tool, launch Disk Cleanup, or open Disk Management.",
        "Managing Files & Folders", "File & Folder Operations:`r`n`r`n"
            . "• Double-Click: Opens folders inside the explorer or launches files in their default Windows application.`r`n"
            . "• Right-Click Context Menu: Cut, Copy, Paste, Copy as path, Create shortcuts, Rename, Delete to Recycle Bin, or view Windows Properties.`r`n"
            . "• New Items: Create folders or text documents with full path editing.",
        "Customizing the View", "View & Sorting Options:`r`n`r`n"
            . "• Layout Modes: Switch between Details, List, and Small icons from the View tab or right-click menu.`r`n"
            . "• Grid Lines: Toggle cell grid lines from the View menu or right-click menu.`r`n"
            . "• Sorting: Sort items by Name, Type, Size, or Date modified in Ascending or Descending order.",
        "About FileManagement", "FileManagement`r`n"
            . "Built with AutoHotkey v2.0`r`n`r`n"
            . "Supports embedded resource icons (Res1–Res7, Res100–Res101), per-file .ico and .lnk icons, base-1000 storage units (B–PB), and native Windows shell integration."
    )

        rootHelp := HelpTree.Add("FileManagement", 0, "Expand")
    firstNode := HelpTree.Add("Overview", rootHelp)
    HelpTree.Add("Navigating Drives & Disks", rootHelp)
    HelpTree.Add("Managing Files & Folders", rootHelp)
    HelpTree.Add("Customizing the View", rootHelp)
    HelpTree.Add("About FileManagement", rootHelp)

    HelpTree.OnEvent("ItemSelect", (TV, ItemID) => (
        title := TV.GetText(ItemID),
        Topics.Has(title) ? (TopicHeader.Text := title, HelpBody.Value := Topics[title]) : ""
    ))

    HelpTree.Modify(firstNode, "Select")
    HelpBody.Value := Topics["Overview"]

    HelpGui.OnEvent("Close", (*) => (HelpGui.Destroy(), HelpGui := 0))
    HelpGui.Show("w640 h372")
}
