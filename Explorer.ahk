#Requires AutoHotkey v2.0
#SingleInstance Force

;@Ahk2Exe-AddResource *14 resources\Res1.ico, 101
;@Ahk2Exe-AddResource *14 resources\Res2.ico, 102
;@Ahk2Exe-AddResource *14 resources\Res3.ico, 103
;@Ahk2Exe-AddResource *14 resources\Res4.ico, 104
;@Ahk2Exe-AddResource *14 resources\Res5.ico, 105
;@Ahk2Exe-AddResource *14 resources\Res6.ico, 106
;@Ahk2Exe-AddResource *14 resources\Res7.ico, 107
;@Ahk2Exe-AddResource *14 resources\Res100.ico, 200
;@Ahk2Exe-AddResource *14 resources\Res101.ico, 201



; State & History
BackStack := []
ForwardStack := []
CurrentDir := ""
ClipboardFile := ""
ClipboardAction := ""
SelectedTreePath := ""
DrivePanelControls := []
ThisPC_ID := 0

; Main Window
MyGui := Gui("+Resize", "FileManagement")
MyGui.SetFont("s10", "Segoe UI")

; --- 1. Top Navigation & Address Bar (y8) ---
ResDir := A_ScriptDir "\resources"
FwdIconPath  := ResDir "\Res100.ico"
HelpIconPath := ResDir "\Res101.ico"

BtnBack := MyGui.Add("Button", "xm y8 w30 h26 +0x40 Disabled")
BtnFwd  := MyGui.Add("Button", "x+4 y8 w30 h26 +0x40 Disabled")
BtnUp   := MyGui.Add("Button", "x+4 y8 w30 h26 +0x40")
BtnHelp := MyGui.Add("Button", "x+4 y8 w30 h26 +0x40")

SetRotatedButtonIcon(BtnFwd,  FwdIconPath,  0,   "", 16, 200)
SetRotatedButtonIcon(BtnBack, FwdIconPath,  180, "", 16, 200)
SetRotatedButtonIcon(BtnUp,   FwdIconPath,  270, "", 16, 200)
SetRotatedButtonIcon(BtnHelp, HelpIconPath, 0,   "?", 22, 201)


PathBox := MyGui.Add("Edit", "x+8 y8 w586 h26 vCurrentPath", "This PC")
BtnGo   := MyGui.Add("Button", "x+4 y8 w45 h26 Default", "Go")

; --- 2. Thin 20px Dropdown Command Bar (y38) ---
FileMenu := Menu()
FileMenu.Add("New Folder`tCtrl+Shift+N", CreateNewFolder)
FileMenu.Add("New Text Document", CreateNewTextFile)
FileMenu.Add("Open Windows Explorer", OpenWinExplorer)
FileMenu.Add()
FileMenu.Add("Exit", (*) => ExitApp())

HomeMenu := Menu()
HomeMenu.Add("Cut`tCtrl+X", (*) => StageClipboard("Cut"))
HomeMenu.Add("Copy`tCtrl+C", (*) => StageClipboard("Copy"))
HomeMenu.Add("Paste`tCtrl+V", PasteClipboard)
HomeMenu.Add("Copy Path", CopySelectedPath)
HomeMenu.Add()
HomeMenu.Add("Rename`tF2", RenameSelected)
HomeMenu.Add("Delete`tDel", DeleteSelected)
HomeMenu.Add("Properties", ShowProperties)

ActionMenu := Menu()
ActionMenu.Add("Open", (*) => OnItemDoubleClick(FileList, FileList.GetNext()))
ActionMenu.Add("Run as administrator", RunAsAdmin)
ActionMenu.Add("Open with...", OpenWithDialog)
ActionMenu.Add()
ActionMenu.Add("Create shortcut", CreateLocalShortcut)
ActionMenu.Add("Send to Desktop (shortcut)", SendToDesktopShortcut)
ActionMenu.Add("Compress to ZIP", SendToZip)
ActionMenu.Add()
ActionMenu.Add("Open Disk Management", (*) => Run("diskmgmt.msc"))

ViewMenu := Menu()
ViewMenu.Add("Details", (*) => SetListViewMode("Report"))
ViewMenu.Add("List", (*) => SetListViewMode("List"))
ViewMenu.Add("Small icons", (*) => SetListViewMode("IconSmall"))
ViewMenu.Add()
ViewMenu.Add("Toggle Grid Lines", ToggleGrid)
ViewMenu.Add("Refresh`tF5", (*) => LoadDirectory(CurrentDir, false))

MyGui.Add("Text", "x0 y58 w2000 h1 BackgroundD9D9D9")

MyGui.SetFont("s8.5", "Segoe UI")
BtnMenuFile   := MyGui.Add("Text", "xm y38 w40 h19 Center +0x200 +0x100 BackgroundFFFFFF", "File")
BtnMenuHome   := MyGui.Add("Text", "x+2 y38 w46 h19 Center +0x200 +0x100 BackgroundFFFFFF", "Home")
BtnMenuAction := MyGui.Add("Text", "x+2 y38 w50 h19 Center +0x200 +0x100 BackgroundFFFFFF", "Action")
BtnMenuView   := MyGui.Add("Text", "x+2 y38 w42 h19 Center +0x200 +0x100 BackgroundFFFFFF", "View")
MyGui.SetFont("s10", "Segoe UI")

BtnMenuFile.OnEvent("Click",   (*) => ShowDropDownMenu(BtnMenuFile, FileMenu))
BtnMenuHome.OnEvent("Click",   (*) => ShowDropDownMenu(BtnMenuHome, HomeMenu))
BtnMenuAction.OnEvent("Click", (*) => ShowDropDownMenu(BtnMenuAction, ActionMenu))
BtnMenuView.OnEvent("Click",   (*) => ShowDropDownMenu(BtnMenuView, ViewMenu))

; --- 3. Custom Icons (Embedded when compiled, or from \resources) ---
ImgList := IL_Create(7)

FolderIconIdx := LoadCustomIcon(ImgList, ResDir "\Res1.ico", "shell32.dll", 4,  101)
DriveIconIdx  := LoadCustomIcon(ImgList, ResDir "\Res2.ico", "shell32.dll", 9,  102)
ExeIconIdx    := LoadCustomIcon(ImgList, ResDir "\Res3.ico", "shell32.dll", 3,  103)
TxtIconIdx    := LoadCustomIcon(ImgList, ResDir "\Res4.ico", "shell32.dll", 71, 104)
LogIconIdx    := LoadCustomIcon(ImgList, ResDir "\Res5.ico", "shell32.dll", 71, 105)
RtfIconIdx    := LoadCustomIcon(ImgList, ResDir "\Res6.ico", "shell32.dll", 2,  106)
OtherIconIdx  := LoadCustomIcon(ImgList, ResDir "\Res7.ico", "shell32.dll", 1,  107)


ExtIconMap := Map("exe", ExeIconIdx, "txt", TxtIconIdx, "log", LogIconIdx, "rtf", RtfIconIdx)


; --- 4. Explorer Panes (y64) ---
FolderTree := MyGui.Add("TreeView", "xm y64 w240 h420 ImageList" ImgList)
FileList   := MyGui.Add("ListView", "x+10 y64 w530 h420 Grid", ["Name", "Type", "Size", "Modified"])
FileList.SetImageList(ImgList, 1)

; --- 5. Right-Pane Windows 10 Context Menu ---
NewSubMenu := Menu()
NewSubMenu.Add("Folder", CreateNewFolder)
NewSubMenu.Add("Text Document", CreateNewTextFile)

SendToSubMenu := Menu()
SendToSubMenu.Add("Desktop (create shortcut)", SendToDesktopShortcut)
SendToSubMenu.Add("Documents", SendToDocuments)
SendToSubMenu.Add("Compressed (zipped) folder", SendToZip)

ViewSubMenu := Menu()
ViewSubMenu.Add("Details", (*) => SetListViewMode("Report"))
ViewSubMenu.Add("List", (*) => SetListViewMode("List"))
ViewSubMenu.Add("Small icons", (*) => SetListViewMode("IconSmall"))
ViewSubMenu.Add()
ViewSubMenu.Add("Show grid lines", ToggleGrid)
ViewSubMenu.Check("Details")
ViewSubMenu.Check("Show grid lines")

SortSubMenu := Menu()
SortSubMenu.Add("Name", (*) => SortByColumn(1))
SortSubMenu.Add("Type", (*) => SortByColumn(2))
SortSubMenu.Add("Size", (*) => SortByColumn(3))
SortSubMenu.Add("Date modified", (*) => SortByColumn(4))
SortSubMenu.Add()
SortSubMenu.Add("Ascending", (*) => SetSortOrder("Sort"))
SortSubMenu.Add("Descending", (*) => SetSortOrder("SortDesc"))
SortSubMenu.Check("Name")
SortSubMenu.Check("Ascending")

CtxMenu := Menu()
CtxMenu.Add("Open", (*) => OnItemDoubleClick(FileList, FileList.GetNext()))
CtxMenu.Add("Run as administrator", RunAsAdmin)
CtxMenu.Add("Open with...", OpenWithDialog)
CtxMenu.Add()
CtxMenu.Add("View", ViewSubMenu)
CtxMenu.Add("Sort by", SortSubMenu)
CtxMenu.Add("Refresh", (*) => LoadDirectory(CurrentDir, false))
CtxMenu.Add()
CtxMenu.Add("Send to", SendToSubMenu)
CtxMenu.Add()
CtxMenu.Add("Cut", (*) => StageClipboard("Cut"))
CtxMenu.Add("Copy", (*) => StageClipboard("Copy"))
CtxMenu.Add("Paste", PasteClipboard)
CtxMenu.Add("Copy as path", CopySelectedPath)
CtxMenu.Add()
CtxMenu.Add("Create shortcut", CreateLocalShortcut)
CtxMenu.Add("Delete", DeleteSelected)
CtxMenu.Add("Rename", RenameSelected)
CtxMenu.Add()
CtxMenu.Add("New", NewSubMenu)
CtxMenu.Add()
CtxMenu.Add("Properties", ShowProperties)
CtxMenu.Default := "Open"

; --- 6. Left-Pane TreeView / Disk Context Menu ---
TreeCtxMenu := Menu()
TreeCtxMenu.Add("Open", (*) => LoadDirectory(SelectedTreePath, true))
TreeCtxMenu.Add("Open in New Explorer Window", (*) => Run('explorer.exe "' SelectedTreePath '"'))
TreeCtxMenu.Add()
TreeCtxMenu.Add("Eject", EjectSelectedDrive)
TreeCtxMenu.Add("Format...", FormatSelectedDrive)
TreeCtxMenu.Add("Disk Cleanup", CleanSelectedDrive)
TreeCtxMenu.Add("Disk Management", (*) => Run("diskmgmt.msc"))
TreeCtxMenu.Add()
TreeCtxMenu.Add("Copy Path", (*) => A_Clipboard := '"' SelectedTreePath '"')
TreeCtxMenu.Add("Properties", (*) => Run('properties "' SelectedTreePath '"'))
TreeCtxMenu.Default := "Open"

; --- 7. Event Bindings ---
BtnBack.OnEvent("Click", GoBack)
BtnFwd.OnEvent("Click", GoForward)
BtnUp.OnEvent("Click", GoUp)
BtnHelp.OnEvent("Click", ShowWindowsHelp)
BtnGo.OnEvent("Click", (*) => NavigateToTypedPath())
FolderTree.OnEvent("ItemSelect", OnFolderSelect)
FolderTree.OnEvent("DoubleClick", (TV, ItemID) => (ItemID ? OnFolderSelect(TV, ItemID) : ""))
FolderTree.OnEvent("ContextMenu", ShowTreeContextMenu)
FileList.OnEvent("DoubleClick", OnItemDoubleClick)
FileList.OnEvent("ContextMenu", ShowContextMenu)
MyGui.OnEvent("Size", OnGuiResize)

OpenWinExplorer(*) => Run('explorer.exe "' (CurrentDir = "This PC" ? "shell:MyComputerFolder" : CurrentDir) '"')

; Launch GUI & Include Logic Files
try {
    LoadDrives()
    ShowThisPCView(false)
    MyGui.Show("w800 h495")
} catch as err {
    MsgBox("Startup Error:`n" err.Message "`n`nFile: " err.File "`nLine: " err.Line, "Error", "Icon!")
}

#HotIf WinActive("ahk_id " MyGui.Hwnd)
F1::ShowWindowsHelp()
!f::ShowDropDownMenu(BtnMenuFile, FileMenu)
!h::ShowDropDownMenu(BtnMenuHome, HomeMenu)
!a::ShowDropDownMenu(BtnMenuAction, ActionMenu)
!v::ShowDropDownMenu(BtnMenuView, ViewMenu)
#HotIf

#Include "%A_ScriptDir%\Explorer_Nav.ahk"
#Include "%A_ScriptDir%\Explorer_Actions.ahk"
