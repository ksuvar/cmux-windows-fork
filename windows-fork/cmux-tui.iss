; Inno Setup script for the unofficial Windows build of cmux-tui.
; Build: cargo build -p cmux-tui --release (in cmux-tui/), write the release tag to
; windows-fork\VERSION.txt, then: ISCC /DAppVersion=<version> windows-fork\cmux-tui.iss
; CI does all of this in .github/workflows/windows-release.yml.

#ifndef AppVersion
  #define AppVersion "0.1.0-dev"
#endif
#define Bin "..\cmux-tui\target\release"

[Setup]
AppId={{6F1C2B7E-3D9A-4E52-9B0C-8A71D4E5C2F1}
AppName=cmux-tui (unofficial Windows build)
AppVersion={#AppVersion}
VersionInfoVersion=0.1.0.0
AppPublisher=ksuvar (unofficial, not affiliated with Manaflow, Inc.)
AppPublisherURL=https://github.com/ksuvar/cmux-windows-fork
DefaultDirName={autopf}\cmux-tui
DefaultGroupName=cmux-tui
DisableProgramGroupPage=yes
; Per-user only: no admin prompt, and the auto-updater can reinstall silently.
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallDisplayIcon={app}\cmux-tui.exe
OutputDir=dist
OutputBaseFilename=cmux-tui-windows-x64-setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes

[Tasks]
Name: "desktopicon"; Description: "Create a &desktop shortcut"; GroupDescription: "Shortcuts:"
Name: "startup"; Description: "Start cmux-tui when I &sign in to Windows"; GroupDescription: "Shortcuts:"; Flags: unchecked
Name: "autoupdate"; Description: "Automatically install &updates (checks daily, never while cmux-tui is running)"; GroupDescription: "Updates:"

[Files]
Source: "{#Bin}\cmux-tui.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Bin}\cmux-tui-hook.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\LICENSE"; DestDir: "{app}"
Source: "..\THIRD_PARTY_LICENSES.md"; DestDir: "{app}"
Source: "..\cmux-tui\ATTRIBUTIONS.md"; DestDir: "{app}"
Source: "..\ghostty\LICENSE"; DestDir: "{app}"; DestName: "LICENSE-ghostty"
Source: "README.txt"; DestDir: "{app}"
Source: "VERSION.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "update.ps1"; DestDir: "{app}"; Flags: ignoreversion

#define Launcher "{sys}\conhost.exe"
#define LaunchArgs '--headless powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File ""{app}\update.ps1""'

[Icons]
; Shortcuts go through update.ps1 -Launch, which offers pending updates before starting cmux-tui.
Name: "{group}\cmux-tui"; Filename: "{#Launcher}"; Parameters: "{#LaunchArgs} -Launch"; IconFilename: "{app}\cmux-tui.exe"; WorkingDir: "{%USERPROFILE}"
Name: "{group}\Check for cmux-tui updates"; Filename: "{#Launcher}"; Parameters: "{#LaunchArgs} -Check"; IconFilename: "{app}\cmux-tui.exe"
Name: "{group}\Uninstall cmux-tui"; Filename: "{uninstallexe}"
Name: "{autodesktop}\cmux-tui"; Filename: "{#Launcher}"; Parameters: "{#LaunchArgs} -Launch"; IconFilename: "{app}\cmux-tui.exe"; WorkingDir: "{%USERPROFILE}"; Tasks: desktopicon
Name: "{userstartup}\cmux-tui"; Filename: "{app}\cmux-tui.exe"; WorkingDir: "{%USERPROFILE}"; Tasks: startup

[Run]
Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\update.ps1"" -Register"; Flags: runhidden; Tasks: autoupdate
Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\update.ps1"" -Unregister"; Flags: runhidden; Tasks: not autoupdate
Filename: "{app}\cmux-tui.exe"; WorkingDir: "{%USERPROFILE}"; Description: "Launch cmux-tui now"; Flags: postinstall nowait skipifsilent

[UninstallRun]
Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\update.ps1"" -Unregister"; Flags: runhidden; RunOnceId: "RemoveUpdaterTask"
; The background server keeps the exe locked; stop it so the uninstaller can delete files.
Filename: "{sys}\taskkill.exe"; Parameters: "/f /im cmux-tui.exe"; Flags: runhidden; RunOnceId: "StopCmuxTui"

[UninstallDelete]
Type: files; Name: "{app}\update.log"
