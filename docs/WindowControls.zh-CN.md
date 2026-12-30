# KWin 协作窗控

[English](WindowControls.md)

主窗口只接入一个可选的 `KosWindowControlsHost`，应用按右侧顺序声明最大化或还原、
最小化和关闭。`KosWindowControls` 提供真实圆点布局和可操作的客户端回退。
圆点 14 像素、命中区 22 × 22 逻辑像素、间距 6 像素、右边距 10.5 像素。
紧邻的头像与窗控垂直居中。迷你播放器保留返回、紧凑和置顶动作。
窗口内部的对话框不单独注册窗控。

宿主用 `buttonLayout` 绑定一个 `Kos.SurfaceShape.WindowControlSlot`。
只有接管确认后才开启 `externalDrawing`。协议可用时同步 `hoverGlyphs`。
缺模块、不支持接管或服务消失时保留公共客户端窗控。不要根据子项名称推断动作。

原生安装可从 QML 导入路径加载版本匹配的协议模块。Flatpak 清单固定 NextKde 模块源码，
在沙箱 SDK 中构建并使用应用内的 QML 路径。不导入宿主插件，不新增 KWin 会话总线权限。

在离线临时虚拟机中使用空配置和 `KMUSIC_REVIEW_DIR`。向 `request.json` 写入
`{"action":"windowControls"}`。`platformReady` 只说明模块已加载，
`compositorActive` 和 `externalDrawing` 同时为真才表示已确认接管。
调整大小前后核对动作列表与几何，比较客户端和合成画面，排查双绘或按钮消失。
同时检查缺模块和接管丢失。配置时加 `-DKMUSIC_BUILD_WINDOW_TESTS=ON`，
在构建目录运行 `ctest -R window-controls --output-on-failure`。
