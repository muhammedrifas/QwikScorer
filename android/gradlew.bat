@echo off
setlocal
set "JAVACMD=java.exe"
if defined JAVA_HOME set "JAVACMD=%JAVA_HOME%\bin\java.exe"
set "WRAP=%~dp0gradle\wrapper"
"%JAVACMD%" "%WRAP%\Bootstrap.java" "%WRAP%\gradle-wrapper.jar"
if errorlevel 1 exit /b 1
"%JAVACMD%" -classpath "%WRAP%\gradle-wrapper.jar" org.gradle.wrapper.GradleWrapperMain %*
exit /b %ERRORLEVEL%
