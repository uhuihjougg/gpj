import router from '@ohos.router';

/**
 * 启动页：应用入口，进入方案列表。
 * 背景图位于 resources/base/media/page_bg.png，替换同名文件即可更换背景。
 */
@Entry
@Component
struct Index {
  build() {
    Stack() {
      // 背景图占位：用户可将自己的图片以同名 page_bg.png 替换此资源
      Image($r('app.media.page_bg'))
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)
      // 半透明蒙版，保证上层文字清晰可读
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#F4F7FC99')

      Column() {
        // 品牌图标占位
        Stack() {
          Text('🛋️')
            .fontSize(42)
        }
        .width(96)
        .height(96)
        .backgroundColor('#FFFFFF')
        .borderRadius(28)
        .shadow({ radius: 16, color: '#1A2B4A1F', offsetY: 6 })
        .margin({ bottom: 24 })

        Text('空间造物局')
          .fontSize(34)
          .fontWeight(FontWeight.Bold)
          .fontColor('#1F2937')
          .margin({ bottom: 12 })

        Text('交互式空间布置与方案编辑')
          .fontSize(17)
          .fontColor('#6B7280')
          .margin({ bottom: 16 })

        Text('为宿舍、社团展位或小型活动空间设计布局，\n摆放物件、调整布局、检查冲突并保存方案。')
          .fontSize(14)
          .fontColor('#9CA3AF')
          .textAlign(TextAlign.Center)
          .lineHeight(22)
          .margin({ bottom: 44 })

        Button('进入方案列表')
          .fontSize(17)
          .fontColor('#FFFFFF')
          .width(220)
          .height(50)
          .borderRadius(25)
          .backgroundColor('#2F6BFF')
          .onClick(() => {
            router.pushUrl({ url: 'pages/SchemeListPage' });
          })
      }
      .width('100%')
      .padding(24)
      .alignItems(HorizontalAlign.Center)
      .justifyContent(FlexAlign.Center)
    }
    .width('100%')
    .height('100%')
  }
}
