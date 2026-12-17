@echo off
setlocal EnableExtensions
set "ROOT=%~dp0"
set "TOOLS=%ROOT%tools"
set "SDK=%TOOLS%\android-sdk"
set "BT=%SDK%\build-tools\34.0.0"
set "ANDROID_JAR=%SDK%\platforms\android-34\android.jar"
set "APP=%ROOT%app\src\main"
set "BUILD=%ROOT%build"
set "LOG=%ROOT%build.log"
set "PY=C:\Python32-64\python.exe"
set "JAVA_HOME="
for /d %%D in ("%TOOLS%\jdk17\*") do set "JAVA_HOME=%%~fD"
if not defined JAVA_HOME goto fail
set "PATH=%JAVA_HOME%\bin;%BT%;%PATH%"

echo === BUILD START === > "%LOG%"
echo --- render_index.py --- >> "%LOG%"
"%PY%" "%ROOT%render_index.py" >> "%LOG%" 2>&1
if errorlevel 1 goto fail
type "%ROOT%render.log" >> "%LOG%" 2>&1

if exist "%BUILD%" rmdir /s /q "%BUILD%"
mkdir "%BUILD%\gen" "%BUILD%\classes" "%BUILD%\dex"

echo --- aapt2 compile --- >> "%LOG%"
"%BT%\aapt2.exe" compile --dir "%APP%\res" -o "%BUILD%\resources.zip" >> "%LOG%" 2>&1
if errorlevel 1 goto fail

echo --- aapt2 link --- >> "%LOG%"
"%BT%\aapt2.exe" link -o "%BUILD%\unsigned.apk" -I "%ANDROID_JAR%" --manifest "%APP%\AndroidManifest.xml" -A "%APP%\assets" --java "%BUILD%\gen" --min-sdk-version 24 --target-sdk-version 34 "%BUILD%\resources.zip" >> "%LOG%" 2>&1
if errorlevel 1 goto fail

echo --- javac --- >> "%LOG%"
"%JAVA_HOME%\bin\javac.exe" -encoding UTF-8 -source 8 -target 8 -bootclasspath "%ANDROID_JAR%" -classpath "%ANDROID_JAR%" -d "%BUILD%\classes" "%BUILD%\gen\com\mikheev\reviewcards\R.java" "%APP%\java\com\mikheev\reviewcards\MainActivity.java" >> "%LOG%" 2>&1
if errorlevel 1 goto fail

echo --- jar classes --- >> "%LOG%"
"%JAVA_HOME%\bin\jar.exe" cf "%BUILD%\classes.jar" -C "%BUILD%\classes" . >> "%LOG%" 2>&1
if errorlevel 1 goto fail

echo --- d8 --- >> "%LOG%"
call "%BT%\d8.bat" --lib "%ANDROID_JAR%" --min-api 24 --output "%BUILD%\dex" "%BUILD%\classes.jar" >> "%LOG%" 2>&1
if errorlevel 1 goto fail
if not exist "%BUILD%\dex\classes.dex" goto fail

echo --- add classes.dex --- >> "%LOG%"
"%PY%" "%ROOT%add_dex.py" "%BUILD%\unsigned.apk" "%BUILD%\dex\classes.dex" >> "%LOG%" 2>&1
if errorlevel 1 goto fail

echo --- zipalign --- >> "%LOG%"
"%BT%\zipalign.exe" -f -p 4 "%BUILD%\unsigned.apk" "%BUILD%\aligned.apk" >> "%LOG%" 2>&1
if errorlevel 1 goto fail

set "KS=%ROOT%release.keystore"
if not exist "%KS%" (
  echo --- keytool create key --- >> "%LOG%"
  "%JAVA_HOME%\bin\keytool.exe" -genkeypair -v -keystore "%KS%" -storepass reviewcards2026 -keypass reviewcards2026 -alias reviewcards -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Review Cards, OU=Mobile, O=Local, L=Moscow, ST=Moscow, C=RU" >> "%LOG%" 2>&1
  if errorlevel 1 goto fail
)

if exist "%ROOT%ReviewCards v.2.apk" del /f /q "%ROOT%ReviewCards v.2.apk"
echo --- apksigner sign --- >> "%LOG%"
call "%BT%\apksigner.bat" sign --ks "%KS%" --ks-key-alias reviewcards --ks-pass pass:reviewcards2026 --key-pass pass:reviewcards2026 --out "%ROOT%ReviewCards v.2.apk" "%BUILD%\aligned.apk" >> "%LOG%" 2>&1
if errorlevel 1 goto fail

echo --- apksigner verify --- >> "%LOG%"
call "%BT%\apksigner.bat" verify --verbose --print-certs "%ROOT%ReviewCards v.2.apk" >> "%LOG%" 2>&1
if errorlevel 1 goto fail

echo --- aapt2 dump badging --- >> "%LOG%"
"%BT%\aapt2.exe" dump badging "%ROOT%ReviewCards v.2.apk" >> "%LOG%" 2>&1

copy /y "%ROOT%ReviewCards v.2.apk" "%USERPROFILE%\Desktop\ReviewCards v.2.apk" >nul 2>&1
for %%F in ("%ROOT%ReviewCards v.2.apk") do echo APK_SIZE=%%~zF >> "%LOG%"
"%PY%" "%ROOT%inspect_apk.py" >> "%LOG%" 2>&1
"%PY%" "%ROOT%pack_release.py" >> "%LOG%" 2>&1
if exist "%ROOT%publish.ps1" powershell -NoProfile -ExecutionPolicy Bypass -File "%ROOT%publish.ps1" >> "%LOG%" 2>&1
echo === BUILD_SUCCESS === >> "%LOG%"
exit /b 0

:fail
echo === BUILD_FAILED code=%errorlevel% === >> "%LOG%"
exit /b 1