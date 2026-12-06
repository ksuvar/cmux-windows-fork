; Inno Setup script for the unofficial Windows build of cmux-tui.
; Build: cargo build -p cmux-tui --release (in cmux-tui/), then ISCC windows-fork\cmux-tui.iss

#define AppVersion "0.1.0"
#define Bin "..\cmux-tui\target\release"

[Setup]
AppId={{6F1C2B7E-3D9A-4E52-9B0C-8A71D4E5C2F1}
AppName=cmux-tui (unofficial Windows build)
AppVersion={#AppVersion}
AppPublisher=ksuvar (unofficial, not affiliated with Manaflow, Inc.)
AppPublisherURL=https://github.com/ksuvar/cmux-windows-fork
DefaultDirName={autopf}\cmux-tui
DefaultGroupName=cmux-tui
DisableProgramGroupPage=yes
; Per-user install by default, so no admin prompt; the dialog still allows all-users.
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallDisplayIcon={app}\cmux-tui.exe
OutputDir=dist
OutputBaseFilename=cmux-tui-windows-x64-setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Tasks]
Name: "desktopicon"; Description: "Create a &desktop shortcut"; GroupDescription: "Shortcuts:"
Name: "startup"; Description: "Start cmux-tui when I &sign in to Windows"; GroupDescription: "Shortcuts:"; Flags: unchecked

[Files]
Source: "{#Bin}\cmux-tui.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Bin}\cmux-tui-hook.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\LICENSE"; DestDir: "{app}"
Source: "..\THIRD_PARTY_LICENSES.md"; DestDir: "{app}"
Source: "..\cmux-tui\ATTRIBUTIONS.md"; DestDir: "{app}"
Source: "..\ghostty\LICENSE"; DestDir: "{app}"; DestName: "LICENSE-ghostty"
Source: "README.txt"; DestDir: "{app}"

[Icons]
Name: "{group}\cmux-tui"; Filename: "{app}\cmux-tui.exe"; WorkingDir: "{%USERPROFILE}"
Name: "{group}\Uninstall cmux-tui"; Filename: "{uninstallexe}"
Name: "{autodesktop}\cmux-tui"; Filename: "{app}\cmux-tui.exe"; WorkingDir: "{%USERPROFILE}"; Tasks: desktopicon
Name: "{userstartup}\cmux-tui"; Filename: "{app}\cmux-tui.exe"; WorkingDir: "{%USERPROFILE}"; Tasks: startup

[Run]
Filename: "{app}\cmux-tui.exe"; WorkingDir: "{%USERPROFILE}"; Description: "Launch cmux-tui now"; Flags: postinstall nowait skipifsilent

[UninstallRun]
; The background server keeps the exe locked; stop it so the uninstaller can delete files.
Filename: "{sys}\taskkill.exe"; Parameters: "/f /im cmux-tui.exe"; Flags: runhidden; RunOnceId: "StopCmuxTui"
