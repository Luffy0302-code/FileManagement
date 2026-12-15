#Requires AutoHotkey v2.0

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
MyGui := Gui("+Resize", "AHK File Explorer")
MyGui.SetFont("s10", "Segoe UI")

; --- Top Menu Bar ---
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

ViewMenu := Menu()
ViewMenu.Add("Refresh`tF5", (*) => LoadDirectory(CurrentDir, false))
ViewMenu.Add("Toggle Grid Lines", ToggleGrid)

MainMenu := MenuBar()
MainMenu.Add("&File", FileMenu)
MainMenu.Add("&Home", HomeMenu)
MainMenu.Add("&View", ViewMenu)
MyGui.MenuBar := MainMenu

; --- Navigation Bar ---
ResDir := A_ScriptDir "\resources"
FwdIconPath  := ResDir "\Res100.ico"
HelpIconPath := ResDir "\Res101.ico"

BtnBack := MyGui.Add("Button", "xm y8 w30 h26 +0x40 Disabled")
BtnFwd  := MyGui.Add("Button", "x+4 y8 w30 h26 +0x40 Disabled")
BtnUp   := MyGui.Add("Button", "x+4 y8 w30 h26 +0x40")
BtnHelp := MyGui.Add("Button", "x+4 y8 w30 h26 +0x40")

SetRotatedButtonIcon(BtnFwd,  FwdIconPath,  0,   "", 16)
SetRotatedButtonIcon(BtnBack, FwdIconPath,  180, "", 16)
SetRotatedButtonIcon(BtnUp,   FwdIconPath,  270, "", 16)
SetRotatedButtonIcon(BtnHelp, HelpIconPath, 0,   "?", 22)

PathBox := MyGui.Add("Edit", "x+8 y8 w586 h26 vCurrentPath", "This PC")
BtnGo   := MyGui.Add("Button", "x+4 y8 w45 h26 Default", "Go")

; --- Custom Icons (\resources) ---
ImgList := IL_Create(7)

FolderIconIdx := LoadCustomIcon(ImgList, ResDir "\Res1.ico", "shell32.dll", 4)
DriveIconIdx  := LoadCustomIcon(ImgList, ResDir "\Res2.ico", "shell32.dll", 9)
ExeIconIdx    := LoadCustomIcon(ImgList, ResDir "\Res3.ico", "shell32.dll", 3)
TxtIconIdx    := LoadCustomIcon(ImgList, ResDir "\Res4.ico", "shell32.dll", 71)
LogIconIdx    := LoadCustomIcon(ImgList, ResDir "\Res5.ico", "shell32.dll", 71)
RtfIconIdx    := LoadCustomIcon(ImgList, ResDir "\Res6.ico", "shell32.dll", 2)
OtherIconIdx  := LoadCustomIcon(ImgList, ResDir "\Res7.ico", "shell32.dll", 1)

ExtIconMap := Map("exe", ExeIconIdx, "txt", TxtIconIdx, "log", LogIconIdx, "rtf", RtfIconIdx)

; --- Explorer Panes ---
FolderTree := MyGui.Add("TreeView", "xm y+10 w240 h440 ImageList" ImgList)
FileList := MyGui.Add("ListView", "x+10 w530 h440 Grid", ["Name", "Type", "Size", "Modified"])
FileList.SetImageList(ImgList, 1)

; --- Right-Pane Windows 10 Context Menu ---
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

; --- Left-Pane TreeView / Disk Context Menu ---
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

; --- Event Bindings ---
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
LoadDrives()
ShowThisPCView(false)
MyGui.Show("w800 h510")

#HotIf WinActive("ahk_id " MyGui.Hwnd)
F1::ShowWindowsHelp()
#HotIf

#Include "%A_ScriptDir%\Explorer_Nav.ahk"
#Include "%A_ScriptDir%\Explorer_Actions.ahk"
