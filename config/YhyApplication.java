// 已废弃：不再内嵌百度地图 SDK。
// flutter_baidu_mapapi 插件的 native 核心类在本工程打包环境下未进 dex，
// 继承 BmfMapApplication 会导致 App 启动即崩溃（"屡次停止运行"）。
// 员工轨迹已改为「列表 + 系统浏览器打开百度地图网页版」，无需自定义 Application。
// 本文件保留为空占位，构建脚本 build.sh 不会把它复制进编译工程。
