# Calendar

本地日历。

> 本项目用 [Moonbow](https://github.com/xlz-star/moonbow)（mb）框架改写自 [Ray0907/gpui-calendar](https://github.com/Ray0907/gpui-calendar)。原版使用 Rust 和 GPUI，这一版使用 MoonBit。

## 功能

- 日、周、月、年四种视图，拖动即可新建日程，支持撤销和重做
- 浅色、深色或跟随系统，可以改强调色、背景色和每个日历的颜色
- 可以设置每周从哪天开始
- 数据只存在本机，放在系统配置目录的 `moonbow-calendar` 下

## 运行

先安装 [MoonBit 工具链](https://www.moonbitlang.com/download/)、Node.js 和系统的 C 编译器，然后在仓库根目录执行：

```sh
moon run main
```

快捷键：`D` `W` `M` `Y` 切换视图，`T` 回到今天，`N` 新建日程，方向键移动。

项目使用 Moonbow 0.13。装了它的命令行工具 [mb](https://github.com/xlz-star/moonbow/tree/main/cli)（0.14.0 以上）的话，也可以用：

```sh
mb run     # 运行
mb build   # 打包成桌面应用，macOS 上是 _build/macos/release/ 里的 .app
```

目前只在 macOS 上验证过构建、测试和运行。`cmd/` 下有安卓、iOS、鸿蒙的入口代码，但没有配套的原生工程，还不能直接打包。

## 和原版的关系

基于原版的 [b2d70f2d](https://github.com/Ray0907/gpui-calendar/tree/b2d70f2d) 版改写。交互、布局、配色和文件格式参考原版。这一版新增了自适应布局、每周起始日和时间格式设置，首次打开是空日历，配置目录也和原版分开。

这是独立维护的改写版，这一版的问题请提到本仓库，不要打扰原作者。

## 许可证

MIT，与原版相同，原作者的版权声明见 [LICENSE](LICENSE)。依赖的许可证见 [NOTICE](NOTICE) 和 [licenses/](licenses/)。
