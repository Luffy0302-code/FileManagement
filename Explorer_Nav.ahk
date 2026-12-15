#Requires AutoHotkey v2.0

GetDriveDisplayTitle(driveLetter) {
    driveRoot := driveLetter ":\"
    dType := DriveGetType(driveRoot)
    label := ""
    if IsDriveInserted(driveRoot) {
        try label := DriveGetLabel(driveRoot)
    }
    if (label != "")
        return label " (" driveLetter ":)"

    if (driveLetter = "A" || driveLetter = "B")
        return "Floppy Disk Drive (" driveLetter ":)"
    if (dType = "CDROM")
        return "DVD/CD Drive (" driveLetter ":)"
    if (dType = "Removable")
        return "Removable Disk (" driveLetter ":)"
    return "Local Disk (" driveLetter ":)"
}

IsDriveInserted(driveRoot) {
    if (DriveGetStatus(driveRoot) != "Ready")
        return false
    fs := ""
    try fs := DriveGetFileSystem(driveRoot)
    if (fs = "")
        return false
    cap := 0
    try cap := DriveGetCapacity(driveRoot)
    return (cap > 0)
}

LoadDrives() {
    global ThisPC_ID := FolderTree.Add("This PC", 0, "Icon" DriveIconIdx " Expand")
    for drive in StrSplit(DriveGetList()) {
        driveRoot := drive ":\"
        displayName := GetDriveDisplayTitle(drive)
        rootID := FolderTree.Add(displayName, ThisPC_ID, "Icon" DriveIconIdx)
        if IsDriveInserted(driveRoot)
            AddSubFolders(driveRoot, rootID)
    }
}

AddSubFolders(folderPath, parentID) {
    try {
        loop files, RTrim(folderPath, "\") "\*", "D" {
            if InStr(A_LoopFileAttrib, "H") || InStr(A_LoopFileAttrib, "S")
                continue
            FolderTree.Add(A_LoopFileName, parentID, "Icon" FolderIconIdx)
        }
    }
}

GetTreeItemPath(TV, ItemID) {
    if (!ItemID || ItemID = ThisPC_ID)
        return "This PC"

    parts := []
    currID := ItemID
    while (currID && currID != ThisPC_ID) {
        txt := TV.GetText(currID)
        parentID := TV.GetParent(currID)
        if (parentID = ThisPC_ID) {
            if RegExMatch(txt, "\(([A-Za-z]:)\)", &m)
                txt := m[1] "\"
        }
        parts.InsertAt(1, txt)
        currID := parentID
    }

    if (parts.Length = 0)
        return "This PC"

    fullPath := parts[1]
    loop parts.Length - 1 {
        fullPath := RTrim(fullPath, "\") "\" parts[A_Index + 1]
    }
    return fullPath
}

CheckDriveReady(targetPath) {
    if (targetPath = "This PC")
        return true
    driveLetter := SubStr(targetPath, 1, 2)
    if !(driveLetter ~= "^[A-Za-z]:$")
        return true

    driveRoot := driveLetter "\"
    if !IsDriveInserted(driveRoot) {
        dType := DriveGetType(driveRoot)
        label := (SubStr(driveLetter, 1, 1) ~= "i)^(A|B)$") ? "floppy disk drive"
               : (dType = "CDROM") ? "optical drive (CD/DVD)"
               : (dType = "Removable") ? "removable drive" : "drive"
        MsgBox("Please insert a disk into " label " (" driveLetter ").", "Drive Not Ready", "Icon!")
        return false
    }
    return true
}

OnFolderSelect(TV, ItemID) {
    if !ItemID
        return
    fullPath := GetTreeItemPath(TV, ItemID)

    if (fullPath = "This PC") {
        ShowThisPCView(true)
        return
    }

    if !CheckDriveReady(fullPath)
        return

    if !TV.GetChild(ItemID)
        AddSubFolders(fullPath, ItemID)

    LoadDirectory(fullPath, true)
}

ShowThisPCView(recordHistory := true) {
    global CurrentDir, DrivePanelControls
    if (recordHistory && CurrentDir != "" && CurrentDir != "This PC") {
        BackStack.Push(CurrentDir)
        ForwardStack.Length := 0
    }

    CurrentDir := "This PC"
    PathBox.Value := "This PC"
    UpdateNavButtons()

    FileList.Visible := false
    ClearDrivePanel()

    yPos := 68
    for drive in StrSplit(DriveGetList()) {
        driveRoot := drive ":\"
        title := GetDriveDisplayTitle(drive)

               hDriveIco := A_IsCompiled ? LoadEmbeddedHIcon(102, 24) : 0
        if (hDriveIco)
            pic := MyGui.Add("Picture", "x265 y" yPos " w24 h24", "HICON:" hDriveIco)
        else
            pic := MyGui.Add("Picture", "x265 y" yPos " w24 h24 Icon1", FileExist(ResDir "\Res2.ico") ? ResDir "\Res2.ico" : "*icon9 shell32.dll")

        MyGui.SetFont("s10 Bold", "Segoe UI")
        lblTitle := MyGui.Add("Text", "x296 y" (yPos - 2) " w260 h20", title)
        MyGui.SetFont("s9 Norm", "Segoe UI")

        BindDriveClick(pic, driveRoot)
        BindDriveClick(lblTitle, driveRoot)

        if IsDriveInserted(driveRoot) {
            totalBytes := DriveGetCapacity(driveRoot) * 1048576
            freeBytes  := DriveGetSpaceFree(driveRoot) * 1048576
            usedBytes  := totalBytes - freeBytes
            pctUsed    := (totalBytes > 0) ? Round((usedBytes / totalBytes) * 100) : 0

            freeStr  := FormatStorageSize(freeBytes)
            totalStr := FormatStorageSize(totalBytes)

            barColor := (pctUsed >= 90) ? "cD93025" : "c0078D7"
            prog := MyGui.Add("Progress", "x296 y" (yPos + 20) " w220 h14 Range0-100 BackgroundE1E1E1 " barColor, pctUsed)
            lblSpace := MyGui.Add("Text", "x296 y" (yPos + 36) " w280 h18 c555555", freeStr " free of " totalStr " (" pctUsed "% used)")

            BindDriveClick(lblSpace, driveRoot)
            DrivePanelControls.Push(pic, lblTitle, prog, lblSpace)
        } else {
            lblEmpty := MyGui.Add("Text", "x296 y" (yPos + 20) " w240 h20 c777777", "No disk inserted")
            BindDriveClick(lblEmpty, driveRoot)
            DrivePanelControls.Push(pic, lblTitle, lblEmpty)
        }

        yPos += 66
    }
}

BindDriveClick(ctrl, path) {
    if !(ctrl is Gui.Progress)
        ctrl.OnEvent("Click", (*) => LoadDirectory(path, true))
}

ClearDrivePanel() {
    global DrivePanelControls
    for ctrl in DrivePanelControls {
        try DllCall("DestroyWindow", "Ptr", ctrl.Hwnd)
    }
    DrivePanelControls := []
}

NavigateToTypedPath() {
    typedPath := Trim(PathBox.Value)
    if (StrLower(typedPath) = "this pc" || StrLower(typedPath) = "computer") {
        ShowThisPCView(true)
        return
    }
    if !CheckDriveReady(typedPath) {
        PathBox.Value := CurrentDir
        return
    }
    if DirExist(typedPath) {
        LoadDirectory(typedPath, true)
    } else if FileExist(typedPath) {
        try Run(typedPath)
    } else {
        MsgBox("The path '" typedPath "' does not exist.", "Invalid Path", "Icon!")
        PathBox.Value := CurrentDir
    }
}

LoadDirectory(folderPath, recordHistory := true) {
    global CurrentDir
    if (folderPath = "This PC") {
        ShowThisPCView(recordHistory)
        return
    }

    cleanPath := RTrim(folderPath, "\")
    if (StrLen(cleanPath) = 2 && SubStr(cleanPath, 2, 1) = ":")
        cleanPath .= "\"

    if !CheckDriveReady(cleanPath)
        return

    if !DirExist(cleanPath)
        return

    ClearDrivePanel()
    FileList.Visible := true
    FileList.Redraw()

    if (recordHistory && CurrentDir != "" && CurrentDir != cleanPath) {
        BackStack.Push(CurrentDir)
        ForwardStack.Length := 0
    }

    CurrentDir := cleanPath
    PathBox.Value := CurrentDir
    UpdateNavButtons()

    FileList.Opt("-Redraw")
    FileList.Delete()
    searchBase := RTrim(CurrentDir, "\")

    try {
        loop files, searchBase "\*", "D" {
            if InStr(A_LoopFileAttrib, "H") || InStr(A_LoopFileAttrib, "S")
                continue
            modTime := FormatTime(A_LoopFileTimeModified, "yyyy-MM-dd HH:mm")
            FileList.Add("Icon" FolderIconIdx, A_LoopFileName, "Folder", "", modTime)
        }
    }

    try {
        loop files, searchBase "\*", "F" {
            if InStr(A_LoopFileAttrib, "H") || InStr(A_LoopFileAttrib, "S")
                continue
            ext := StrLower(A_LoopFileExt)
            iconToUse := GetFileIconIndex(A_LoopFileFullPath, ext)
            sizeFormatted := FormatStorageSize(A_LoopFileSize)
            modTime := FormatTime(A_LoopFileTimeModified, "yyyy-MM-dd HH:mm")
            FileList.Add("Icon" iconToUse, A_LoopFileName, "File", sizeFormatted, modTime)
        }
    }

    FileList.ModifyCol(1, 240)
    FileList.ModifyCol(2, 70)
    FileList.ModifyCol(3, 85)
    FileList.ModifyCol(4, 130)
    FileList.Opt("+Redraw")
}

GoBack(*) {
    if (BackStack.Length = 0)
        return
    ForwardStack.Push(CurrentDir)
    LoadDirectory(BackStack.Pop(), false)
}

GoForward(*) {
    if (ForwardStack.Length = 0)
        return
    BackStack.Push(CurrentDir)
    LoadDirectory(ForwardStack.Pop(), false)
}

GoUp(*) {
    if (CurrentDir = "This PC")
        return
    if (StrLen(RTrim(CurrentDir, "\")) = 2) {
        ShowThisPCView(true)
        return
    }
    parentDir := RegExReplace(RTrim(CurrentDir, "\"), "\\[^\\]+$")
    if (parentDir != "" && parentDir != RTrim(CurrentDir, "\"))
        LoadDirectory(parentDir, true)
}

UpdateNavButtons() {
    BtnBack.Enabled := (BackStack.Length > 0)
    BtnFwd.Enabled  := (ForwardStack.Length > 0)
}
