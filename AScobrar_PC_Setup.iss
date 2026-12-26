[Setup]
AppId={{8C2F4E1B-5D91-4B8A-9E67-112233445566}
AppName=AScobrar - Avrora Soft
AppVersion=1.0.0
AppPublisher=Avrora Soft - Vibola LLC
DefaultDirName={autopf}\AScobrar
DefaultGroupName=AScobrar - Avrora Soft
OutputDir=C:\AScobrar\dist
OutputBaseFilename=AScobrar_PC_ES_Setup_v1.0.0
SetupIconFile=C:\AScobrar\AScobrar_pc\AScobrar_pc_es\windows\runner\resources\app_icon.ico
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=lowest

[Languages]
Name: "spanish"; MessagesFile: "compiler:Languages\Spanish.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"
Name: "installdemo"; Description: "Instalar base de datos de ejemplo (15 clientes con créditos en pago)"; GroupDescription: "Base de datos opcional:"; Flags: unchecked

[Files]
Source: "C:\AScobrar\AScobrar_pc\AScobrar_pc_es\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "C:\AScobrar\install_demo_db.flag"; DestDir: "{app}"; Tasks: installdemo; Flags: ignoreversion

[Icons]
Name: "{group}\AScobrar"; Filename: "{app}\ascobrar_pc_es.exe"
Name: "{autodesktop}\AScobrar"; Filename: "{app}\ascobrar_pc_es.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\ascobrar_pc_es.exe"; Description: "Iniciar AScobrar ahora"; Flags: nowait postinstall skipifsilent
