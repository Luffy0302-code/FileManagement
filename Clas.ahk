#Requires AutoHotkey v2.0

; Navigation History Stacks
BackStack := []
ForwardStack := []
CurrentDir := ""

; Create Main Window & Menu Bar
MyGui := Gui("+Resize", "AHK File Explorer")
MyGui.SetFont("s10", "Segoe UI")

; --- 1. Menu Bar (File, Home, View) ---
FileMenu := Menu()
FileMenu.Add("New Folder`tCtrl+Shift+N", (*) => CreateNewFolder())
FileMenu.Add("Open Windows Explorer", (*) => Run('explorer.exe "' CurrentDir '"'))
FileMenu.Add()
FileMenu.Add("Exit", (*) => ExitApp())

HomeMenu := Menu()
HomeMenu.Add("Copy Path", (*) => CopySelectedPath())
HomeMenu.Add("Rename`tF2", (*) => RenameSelected())
HomeMenu.Add("Delete`tDel", (*) => DeleteSelected())

ViewMenu := Menu()
ViewMenu.Add("Refresh`tF5", (*) => LoadDirectory(CurrentDir, false))
ViewMenu.Add("Toggle Grid Lines", (*) => ToggleGrid())

MainMenu := MenuBar()
MainMenu.Add("&File", FileMenu)
MainMenu.Add("&Home", HomeMenu)
MainMenu.Add("&View", ViewMenu)
MyGui.MenuBar := MainMenu

; --- 2. Navigation Bar with Native Windows Management Icons ---
BtnBack := MyGui.Add("Button", "xm y8 w30 h26 Disabled")
BtnFwd  := MyGui.Add("Button", "x+4 y8 w30 h26 Disabled")
BtnUp   := MyGui.Add("Button", "x+4 y8 w30 h26")

SetButtonIcon(BtnBack, "ieframe.dll", 204, "←")
SetButtonIcon(BtnFwd,  "ieframe.dll", 205, "→")
SetButtonIcon(BtnUp,   "shell32.dll", 147, "↑")

PathBox := MyGui.Add("Edit", "x+8 y8 w620 h26 vCurrentPath", "C:\")
BtnGo   := MyGui.Add("Button", "x+4 y8 w45 h26 Default", "Go")

; --- 3. ImageList Setup for Res1.ico ---
ImgList := IL_Create(2) ; Create a small (16x16) ImageList
IconPath := A_ScriptDir "\Res1.ico"

if FileExist(IconPath) {
    FolderIconIdx := IL_Add(ImgList, IconPath, 1) ; Index 1: Custom Res1.ico
} else {
    ; Fallback to standard Windows yellow folder if Res1.ico isn't found
    FolderIconIdx := IL_Add(ImgList, "shell32.dll", 4)
}
FileIconIdx := IL_Add(ImgList, "shell32.dll", 1) ; Index 2: Generic File Icon

; --- 4. Main Explorer Panes ---
FolderTree := MyGui.Add("TreeView", "xm y+10 w240 h440 ImageList" ImgList)
FileList   := MyGui.Add("ListView", "x+10 w530 h440 Grid", ["Name", "Type", "Size (KB)", "Modified"])
FileList.SetImageList(ImgList, 1) ; 1 = Small icons for Report/Details view

; --- 5. Right-Click Context Menu ---
CtxMenu := Menu()
CtxMenu.Add("Open", (*) => OnItemDoubleClick(FileList, FileList.GetNext()))
CtxMenu.Add("Copy Full Path", (*) => CopySelectedPath())
CtxMenu.Add()
CtxMenu.Add("New Folder", (*) => CreateNewFolder())
CtxMenu.Add("Rename", (*) => RenameSelected())
CtxMenu.Add("Delete", (*) => DeleteSelected())

; --- Event Bindings ---
BtnBack.OnEvent("Click", GoBack)
BtnFwd.OnEvent("Click", GoForward)
BtnUp.OnEvent("Click", GoUp)
BtnGo.OnEvent("Click", (*) => NavigateToTypedPath())
FolderTree.OnEvent("ItemSelect", OnFolderSelect)
FileList.OnEvent("DoubleClick", OnItemDoubleClick)
FileList.OnEvent("ContextMenu", ShowContextMenu)
MyGui.OnEvent("Size", OnGuiResize)

; Initialize
LoadDrives()
LoadDirectory("C:\", false)
MyGui.Show("w800 h510")

; ================= FUNCTIONS =================

SetButtonIcon(BtnCtrl, DllFile, IconIndex, FallbackText := "") {
    try {
        hIcon := LoadPicture(DllFile, "w16 h16 Icon" IconIndex, &imgType)
        SendMessage(0x00F7, 1, hIcon, BtnCtrl.Hwnd)
    } catch {
        BtnCtrl.Text := FallbackText
    }
}

LoadDrives() {
    for drive in StrSplit(DriveGetList()) {
        ; Apply FolderIconIdx to root drives in the TreeView
        rootID := FolderTree.Add(drive ":\", 0, "Icon" FolderIconIdx)
        AddSubFolders(drive ":\", rootID)
    }
}

AddSubFolders(folderPath, parentID) {
    try {
        loop files, RTrim(folderPath, "\") "\*", "D" {
            if InStr(A_LoopFileAttrib, "H") || InStr(A_LoopFileAttrib, "S")
                continue
            ; Apply FolderIconIdx to every subfolder in the TreeView
            FolderTree.Add(A_LoopFileName, parentID, "Icon" FolderIconIdx)
        }
    }
}

OnFolderSelect(TV, ItemID) {
    fullPath := TV.GetText(ItemID)
    parentID := TV.GetParent(ItemID)
    while parentID {
        fullPath := TV.GetText(parentID) "\" fullPath
        parentID := TV.GetParent(parentID)
    }
    fullPath := StrReplace(fullPath, "\\", "\")

    if !TV.GetChild(ItemID)
        AddSubFolders(fullPath, ItemID)

    LoadDirectory(fullPath, true)
}

NavigateToTypedPath() {
    typedPath := Trim(PathBox.Value)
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
    cleanPath := RTrim(folderPath, "\")
    if (StrLen(cleanPath) = 2 && SubStr(cleanPath, 2, 1) = ":")
        cleanPath .= "\"

    if !DirExist(cleanPath)
        return

    if (recordHistory && CurrentDir != "" && CurrentDir != cleanPath) {
        BackStack.Push(CurrentDir)
        ForwardStack.Length := 0
    }

    CurrentDir := cleanPath
    PathBox.Value := CurrentDir
    UpdateNavButtons()

    FileList.Delete()
    searchBase := RTrim(CurrentDir, "\")

    ; 1. Load Folders with Res1.ico (Icon1)
    try {
        loop files, searchBase "\*", "D" {
            if InStr(A_LoopFileAttrib, "H") || InStr(A_LoopFileAttrib, "S")
                continue
            modTime := FormatTime(A_LoopFileTimeModified, "yyyy-MM-dd HH:mm")
            FileList.Add("Icon" FolderIconIdx, A_LoopFileName, "Folder", "", modTime)
        }
    }

    ; 2. Load Files with generic document icon (Icon2)
    try {
        loop files, searchBase "\*", "F" {
            if InStr(A_LoopFileAttrib, "H") || InStr(A_LoopFileAttrib, "S")
                continue
            sizeKB := Round(A_LoopFileSize / 1024, 1)
            modTime := FormatTime(A_LoopFileTimeModified, "yyyy-MM-dd HH:mm")
            FileList.Add("Icon" FileIconIdx, A_LoopFileName, "File", sizeKB, modTime)
        }
    }

    FileList.ModifyCol(1, 240)
    FileList.ModifyCol(2, 70)
    FileList.ModifyCol(3, 80)
    FileList.ModifyCol(4, 130)
}

; --- Navigation Actions ---
GoBack(*) {
    if (BackStack.Length = 0)
        return
    ForwardStack.Push(CurrentDir)
    prevDir := BackStack.Pop()
    LoadDirectory(prevDir, false)
}

GoForward(*) {
    if (ForwardStack.Length = 0)
        return
    BackStack.Push(CurrentDir)
    nextDir := ForwardStack.Pop()
    LoadDirectory(nextDir, false)
}

GoUp(*) {
    parentDir := RegExReplace(RTrim(CurrentDir, "\"), "\\[^\\]+$")
    if (parentDir != "" && parentDir != RTrim(CurrentDir, "\"))
        LoadDirectory(parentDir, true)
}

UpdateNavButtons() {
    BtnBack.Enabled := (BackStack.Length > 0)
    BtnFwd.Enabled  := (ForwardStack.Length > 0)
}

; --- File & Menu Actions ---
OnItemDoubleClick(LV, RowNumber) {
    if !RowNumber
        return
    itemName := LV.GetText(RowNumber, 1)
    itemType := LV.GetText(RowNumber, 2)
    targetPath := RTrim(CurrentDir, "\") "\" itemName

    if (itemType = "Folder")
        LoadDirectory(targetPath, true)
    else
        try Run(targetPath)
}

ShowContextMenu(LV, Item, IsRightClick, X, Y) {
    if (Item > 0)
        LV.Modify(Item, "Select Focus")
    CtxMenu.Show(X, Y)
}

GetSelectedFullPath() {
    row := FileList.GetNext()
    if !row
        return ""
    return RTrim(CurrentDir, "\") "\" FileList.GetText(row, 1)
}

CopySelectedPath() {
    path := GetSelectedFullPath()
    A_Clipboard := (path != "") ? path : CurrentDir
}

CreateNewFolder() {
    ib := InputBox("Enter new folder name:", "New Folder", "w300 h130")
    if (ib.Result = "OK" && Trim(ib.Value) != "") {
        newPath := RTrim(CurrentDir, "\") "\" Trim(ib.Value)
        try {
            DirCreate(newPath)
            LoadDirectory(CurrentDir, false)
        } catch as err {
            MsgBox("Could not create folder: " err.Message)
        }
    }
}

RenameSelected() {
    row := FileList.GetNext()
    if !row
        return
    oldName := FileList.GetText(row, 1)
    itemType := FileList.GetText(row, 2)
    oldPath := RTrim(CurrentDir, "\") "\" oldName

    ib := InputBox("Enter new name:", "Rename", "w300 h130", oldName)
    if (ib.Result = "OK" && Trim(ib.Value) != "" && ib.Value != oldName) {
        newPath := RTrim(CurrentDir, "\") "\" Trim(ib.Value)
        try {
            if (itemType = "Folder")
                DirMove(oldPath, newPath)
            else
                FileMove(oldPath, newPath)
            LoadDirectory(CurrentDir, false)
        } catch as err {
            MsgBox("Rename failed: " err.Message)
        }
    }
}

DeleteSelected() {
    row := FileList.GetNext()
    if !row
        return
    targetPath := RTrim(GetSelectedFullPath(), "\")

    if MsgBox("Send '" FileList.GetText(row, 1) "' to the Recycle Bin?", "Confirm Delete", "YesNo Icon?") = "Yes" {
        try {
            FileRecycle(targetPath)
            LoadDirectory(CurrentDir, false)
        } catch as err {
            MsgBox("Delete failed: " err.Message)
        }
    }
}

ToggleGrid() {
    static gridOn := true
    gridOn := !gridOn
    FileList.Opt(gridOn ? "+Grid" : "-Grid")
}

OnGuiResize(GuiObj, MinMax, Width, Height) {
    if MinMax = -1
        return
    PathBox.Move(,, Width - 175)
    BtnGo.Move(Width - 55)
    FolderTree.Move(,,, Height - 55)
    FileList.Move(,, Width - 270, Height - 55)
}
