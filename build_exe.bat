@echo off
rem Build UrsaMajor.exe with PyInstaller (Windows, Python 3.10+). Output: dist\UrsaMajor\
cd /d "%~dp0"
python -m pip install -r requirements.txt pyinstaller || goto :err
python -m PyInstaller --noconfirm --windowed --name UrsaMajor --icon src\icon.ico --paths src --hidden-import clipdet_app --add-data "src\thumbnail32.npz;." --exclude-module matplotlib --exclude-module scipy --exclude-module pandas src\launcher.py || goto :err
copy /y docs\*.txt dist\UrsaMajor\ >nul
echo Done: dist\UrsaMajor\UrsaMajor.exe
exit /b 0
:err
echo Build failed.
pause
exit /b 1
