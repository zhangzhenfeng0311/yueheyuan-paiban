#!/bin/bash
# 悦和园派单 App 本机一键编译脚本
# 前置：flutter.zip / jdk17.zip / cmdline-tools.zip 已下载在本目录
set -e

BASE=/d/fbtools
DL="/d/D盘/workbuddy工作文件/APP/_build_tools"
SRC="/d/D盘/workbuddy工作文件/APP/yueheyuan_paiban"   # 主工程（唯一需要你改的地方）
PROJ=$BASE/in/yueheyuan_paiban

echo "===== [0/8] 从主工程同步源码（你只改主工程即可）====="
rm -rf "$PROJ/lib" "$PROJ/config"
cp -r "$SRC/lib" "$PROJ/lib"
cp -r "$SRC/config" "$PROJ/config"
cp "$SRC/pubspec.yaml" "$PROJ/pubspec.yaml"
echo "已同步：lib/ + config/ + pubspec.yaml"

echo "===== [1/8] 解压 JDK 17 ====="
if [ ! -d "$BASE/jdk17" ]; then
  mkdir -p "$BASE/jdk17"
  unzip -q "$DL/jdk17.zip" -d "$BASE/jdk17"
fi
# Microsoft JDK 解压后是 jdk-17.0.x 子目录，找出真正的 JAVA_HOME
JAVA_HOME=$(find "$BASE/jdk17" -maxdepth 2 -type d -name "bin" | head -1 | sed 's|/bin$||')
echo "JAVA_HOME=$JAVA_HOME"
export JAVA_HOME
export PATH="$JAVA_HOME/bin:$PATH"
java -version 2>&1 | head -2

echo "===== [2/8] 解压 Flutter SDK ====="
if [ ! -d "$BASE/flutter" ]; then
  unzip -q "$DL/flutter.zip" -d "$BASE"
fi
export FLUTTER_ROOT="$BASE/flutter"
export PATH="$FLUTTER_ROOT/bin:$PATH"
export PUB_HOSTED_URL="https://pub.flutter-io.cn"
# FLUTTER_STORAGE_BASE_URL 保持官方源（已测通），国内镜像部分路径404会坏事

echo "===== [3/8] 配置 Android SDK 路径 ====="
export ANDROID_HOME="$BASE/android-sdk"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$PATH"

echo "===== [4/8] 接受 Android 许可 + 安装平台组件 ====="
SDKMANAGER="$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager.bat"
yes | "$SDKMANAGER" --licenses > /dev/null 2>&1 || true
"$SDKMANAGER" "platform-tools" "platforms;android-35" "build-tools;35.0.0"

echo "===== [5/8] 生成 Android 构建骨架 ====="
cd "$PROJ"
# 不用删目录（安全守卫会拦批量删除），--overwrite 让官方模板覆盖生成即可
flutter create --overwrite --org com.yueheyuan --project-name yueheyuan_paiban --platforms=android .
# ⚠️⚠️ 关键修复：flutter create --overwrite 会把 lib/main.dart 覆盖成官方 Demo 页！
# 必须在这里把业务源码重新同步回来，否则编出来就是 "Flutter Demo Home Page"
rm -rf "$PROJ/lib" && cp -r "$SRC/lib" "$PROJ/lib"
# create --overwrite 同时把 pubspec.yaml 也盖成官方模板（依赖全丢），必须一起恢复
cp "$SRC/pubspec.yaml" "$PROJ/pubspec.yaml"
if grep -q "ModuleGatePage" "$PROJ/lib/main.dart" && ! grep -q "Flutter Demo Home Page" "$PROJ/lib/main.dart"; then
  echo "✅ 业务源码已恢复（确认非 Demo 页）"
else
  echo "❌ 源码同步失败：main.dart 仍是 Demo 页，中止编译！"
  exit 1
fi
if grep -q "provider:" "$PROJ/pubspec.yaml"; then
  echo "✅ 依赖清单已恢复（provider 等业务依赖在）"
else
  echo "❌ pubspec.yaml 仍是官方模板，依赖缺失，中止编译！"
  exit 1
fi
# 覆盖带相机/相册权限的清单
cp config/AndroidManifest.xml android/app/src/main/AndroidManifest.xml
# Gradle 发行版 + Maven 依赖全换国内镜像（否则国内编译必超时）
sed -i 's|distributionUrl=.*|distributionUrl=https\\://mirrors.cloud.tencent.com/gradle/gradle-8.3-bin.zip|' android/gradle/wrapper/gradle-wrapper.properties
python - <<'PYEOF'
import io
for fn in ['android/build.gradle','android/settings.gradle']:
    s=io.open(fn,encoding='utf-8').read()
    if 'maven.aliyun.com' in s: continue
    s=s.replace('google()\n        mavenCentral()', "maven { url 'https://maven.aliyun.com/repository/google' }\n        maven { url 'https://maven.aliyun.com/repository/central' }\n        maven { url 'https://maven.aliyun.com/repository/gradle-plugin' }\n        google()\n        mavenCentral()")
    s=s.replace('google()\n        mavenCentral()\n        gradlePluginPortal()', "maven { url 'https://maven.aliyun.com/repository/google' }\n        maven { url 'https://maven.aliyun.com/repository/central' }\n        maven { url 'https://maven.aliyun.com/repository/gradle-plugin' }\n        google()\n        mavenCentral()\n        gradlePluginPortal()")
    io.open(fn,'w',encoding='utf-8').write(s)
PYEOF
echo "Gradle/Maven 国内镜像已配置"

echo "===== [6/8] 拉依赖 + 编译 Release APK ====="
flutter pub get
flutter build apk --release

echo "===== [7/8] 交付 APK ====="
APK="$PROJ/build/app/outputs/flutter-apk/app-release.apk"
if [ -f "$APK" ]; then
  cp "$APK" "/d/D盘/workbuddy工作文件/APP/悦和园双模块派单_v1.4.apk"
  echo "✅ 编译成功！APK 已放到: D:\\D盘\\workbuddy工作文件\\APP\\悦和园双模块派单_v1.4.apk"
  ls -lh "/d/D盘/workbuddy工作文件/APP/悦和园双模块派单_v1.4.apk"
else
  echo "❌ 未找到 APK，编译可能失败，请检查上方日志"
  exit 1
fi
