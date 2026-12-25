import router from '@ohos.router';
import common from '@ohos.app.ability.common';
import pasteboard from '@ohos.pasteboard';
import type { BgType, Item, LayoutScheme, Room } from '../model/SpaceModel';
import { BG_TYPES, CANVAS_H, CANVAS_W, getBgMeta, getItemMeta } from '../model/SpaceModel';
import { genId } from '../utils/Geometry';
import { historyManager } from '../manager/HistoryManager';
import {
  initRepository,
  loadSchemes,
  saveSchemes,
  serializeSchemes,
  parseImportSchemes,
  validateSchemeName
} from '../manager/SchemeRepository';

/**
 * 方案列表页：方案命名新建、列表缩略预览、重新打开编辑、删除方案。
 */
@Entry
@Component
struct SchemeListPage {
  @State schemeList: LayoutScheme[] = [];
  @State newName: string = "";
  @State selectBg: BgType = "dorm";
  @State showCreate: boolean = false;
  @State nameError: string = "";
  @State showImport: boolean = false;
  @State importDraft: string = "";
  @State importError: string = "";
  @State exportTip: string = "";
  @State showRename: boolean = false;
  @State renameTargetId: string = "";
  @State renameName: string = "";
  @State renameError: string = "";

  async aboutToAppear() {
    await this.refresh();
  }

  /** 从编辑页返回时刷新列表，保证看到最新保存结果 */
  onPageShow() {
    this.refresh();
  }

  private async refresh(): Promise<void> {
    try {
      await initRepository(getContext(this) as common.UIAbilityContext);
    } catch {
      // 存储初始化失败时仍以空列表进入，避免页面崩溃
    }
    this.schemeList = await loadSchemes();
  }

  private onCreateClick(): void {
    this.nameError = "";
    this.showCreate = true;
  }

  private async createScheme(): Promise<void> {
    const check = validateSchemeName(this.newName, this.schemeList);
    if (!check.ok) {
      this.nameError = check.reason;
      return;
    }
    const now: string = new Date().toLocaleString();
    const scheme: LayoutScheme = {
      id: genId(),
      name: this.newName.trim(),
      bgType: this.selectBg,
      itemList: [],
      rooms: [],
      createTime: now,
      updateTime: now
    };
    this.schemeList = [scheme, ...this.schemeList];
    await saveSchemes(this.schemeList);
    this.newName = "";
    this.nameError = "";
    this.showCreate = false;
    router.pushUrl({ url: "pages/CanvasEditPage", params: { schemeId: scheme.id } });
  }

  private openScheme(scheme: LayoutScheme): void {
    router.pushUrl({ url: "pages/CanvasEditPage", params: { schemeId: scheme.id } });
  }

  private confirmDelete(scheme: LayoutScheme): void {
    AlertDialog.show({
      message: `确定删除方案“${scheme.name}”吗？删除后不可恢复。`,
      primaryButton: {
        value: "取消",
        action: () => {}
      },
      secondaryButton: {
        value: "删除",
        fontColor: "#FF3B30",
        action: async () => {
          this.schemeList = this.schemeList.filter(s => s.id !== scheme.id);
          await saveSchemes(this.schemeList);
          historyManager.reset(scheme.id);
        }
      }
    });
  }

  /** 打开重命名弹窗，填入当前方案名称 */
  private onRenameClick(scheme: LayoutScheme): void {
    this.renameTargetId = scheme.id;
    this.renameName = scheme.name;
    this.renameError = "";
    this.showRename = true;
  }

  /** 确认重命名：校验非空、长度与重名（排除自身），更新名称与更新时间并落盘 */
  private async confirmRename(): Promise<void> {
    const check = validateSchemeName(this.renameName, this.schemeList, this.renameTargetId);
    if (!check.ok) {
      this.renameError = check.reason;
      return;
    }
    const now: string = new Date().toLocaleString();
    this.schemeList = this.schemeList.map((s: LayoutScheme): LayoutScheme => {
      if (s.id === this.renameTargetId) {
        const updated: LayoutScheme = {
          id: s.id,
          name: this.renameName.trim(),
          bgType: s.bgType,
          itemList: s.itemList,
          rooms: s.rooms,
          createTime: s.createTime,
          updateTime: now
        };
        return updated;
      }
      return s;
    });
    await saveSchemes(this.schemeList);
    this.showRename = false;
    this.renameName = "";
    this.renameTargetId = "";
    this.renameError = "";
  }

  private cancelRename(): void {
    this.showRename = false;
    this.renameName = "";
    this.renameTargetId = "";
    this.renameError = "";
  }

  /** 导出单个方案：序列化为 JSON 复制到系统剪贴板（写入剪贴板无需权限） */
  private async exportScheme(scheme: LayoutScheme): Promise<void> {
    const text: string = serializeSchemes([scheme]);
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
    await pasteboard.getSystemPasteboard().setData(data);
    this.exportTip = `已复制方案“${scheme.name}”的 JSON，可在下方导入框长按手动粘贴`;
  }

  /** 为导入方案分配新 id、处理重名，避免与现有方案冲突 */
  private adoptScheme(raw: LayoutScheme, usedNames: Set<string>): LayoutScheme {
    let name: string = raw.name.trim();
    if (usedNames.has(name)) {
      let idx: number = 2;
      while (usedNames.has(`${name} 副本${idx}`)) {
        idx++;
      }
      name = `${name} 副本${idx}`;
    }
    usedNames.add(name);
    const now: string = new Date().toLocaleString();
    const items: Item[] = raw.itemList.map((it: Item): Item => {
      const item: Item = {
        id: genId(),
        type: it.type,
        x: it.x,
        y: it.y,
        width: it.width,
        height: it.height,
        rotate: it.rotate,
        locked: false,
        flipX: false
      };
      return item;
    });
    const rooms: Room[] = raw.rooms.map((r: Room): Room => {
      const room: Room = {
        id: genId(),
        name: r.name,
        x: r.x,
        y: r.y,
        width: r.width,
        height: r.height
      };
      return room;
    });
    const scheme: LayoutScheme = {
      id: genId(),
      name: name,
      bgType: raw.bgType,
      itemList: items,
      rooms: rooms,
      createTime: now,
      updateTime: now
    };
    return scheme;
  }

  /** 确认导入：解析粘贴的 JSON，校验通过后追加到列表并落盘 */
  private async confirmImport(): Promise<void> {
    const parsed: LayoutScheme[] = parseImportSchemes(this.importDraft);
    if (parsed.length === 0) {
      this.importError = "JSON 无效，或未包含可识别的方案（需含名称、底图、物件与房间数组）";
      return;
    }
    const usedNames: Set<string> = new Set(this.schemeList.map(s => s.name.trim()));
    const imported: LayoutScheme[] = parsed.map((raw: LayoutScheme): LayoutScheme => this.adoptScheme(raw, usedNames));
    this.schemeList = [...this.schemeList, ...imported];
    await saveSchemes(this.schemeList);
    this.showImport = false;
    this.importDraft = "";
    this.importError = "";
    this.exportTip = `已导入 ${imported.length} 个方案`;
  }

  /** 列表项缩略预览：底图色块 + 前几个物件的小方块映射 */
  @Builder
  Thumbnail(scheme: LayoutScheme) {
    Stack() {
      Rect()
        .width(48)
        .height(64)
        .fill(getBgMeta(scheme.bgType).fillColor)
        .stroke("#E5EAF2")
        .strokeWidth(1)
      ForEach(scheme.itemList.slice(0, 8), (item: Item) => {
        Rect()
          .width(Math.max(4, item.width / CANVAS_W * 48))
          .height(Math.max(4, item.height / CANVAS_H * 64))
          .fill(getItemMeta(item.type).fillColor)
          .stroke(getItemMeta(item.type).strokeColor)
          .strokeWidth(1)
          .position({
            x: item.x / CANVAS_W * 48,
            y: item.y / CANVAS_H * 64
          })
      }, (item: Item) => item.id)
      ForEach(scheme.rooms, (room: Room) => {
        Rect()
          .width(Math.max(4, room.width / CANVAS_W * 48))
          .height(Math.max(4, room.height / CANVAS_H * 64))
          .fill("#00000000")
          .stroke("#5A6472")
          .strokeWidth(1)
          .position({
            x: room.x / CANVAS_W * 48,
            y: room.y / CANVAS_H * 64
          })
      }, (room: Room) => room.id)
    }
    .width(48)
    .height(64)
    .borderRadius(10)
    .clip(true)
    .margin({ right: 14 })
  }

  @Builder
  SchemeItem(scheme: LayoutScheme) {
    Row() {
      this.Thumbnail(scheme)
      Column() {
        Text(scheme.name)
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor('#1F2937')
          .maxLines(1)
        Text(`${getBgMeta(scheme.bgType).label}｜家具 ${scheme.itemList.length} 件 · 房间 ${scheme.rooms.length} 个`)
          .fontSize(12)
          .fontColor('#6B7280')
          .margin({ top: 4 })
        Text(`更新于 ${scheme.updateTime}`)
          .fontSize(11)
          .fontColor('#9CA3AF')
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      Blank()
      Column() {
        Button("打开")
          .size({ width: 88, height: 40 })
          .fontSize(14)
          .borderRadius(10)
          .backgroundColor('#2F6BFF')
          .fontColor('#FFFFFF')
          .onClick(() => this.openScheme(scheme))
        Button("重命名")
          .size({ width: 88, height: 40 })
          .fontSize(14)
          .borderRadius(10)
          .padding({ left: 6, right: 6 })
          .margin({ top: 8 })
          .backgroundColor('#FFFFFF')
          .fontColor('#333333')
          .border({ width: 1, color: '#E5EAF2' })
          .onClick(() => this.onRenameClick(scheme))
        Button("导出")
          .size({ width: 88, height: 40 })
          .fontSize(14)
          .borderRadius(10)
          .padding({ left: 6, right: 6 })
          .margin({ top: 8 })
          .backgroundColor('#FFFFFF')
          .fontColor('#333333')
          .border({ width: 1, color: '#E5EAF2' })
          .onClick(() => this.exportScheme(scheme))
        Button("删除")
          .size({ width: 88, height: 40 })
          .fontSize(14)
          .borderRadius(10)
          .padding({ left: 6, right: 6 })
          .fontColor('#E5484D')
          .backgroundColor('#FFFFFF')
          .border({ width: 1, color: '#F6D3D5' })
          .margin({ top: 8 })
          .onClick(() => this.confirmDelete(scheme))
      }
    }
    .width("100%")
    .padding(14)
    .backgroundColor("#FFFFFF")
    .borderRadius(14)
    .border({ width: 1, color: '#EDF1F7' })
    .shadow({ radius: 12, color: '#1A2B4A14', offsetY: 4 })
    .margin({ bottom: 12 })
  }

  build() {
    Stack() {
      // 背景图：替换 media/page_bg.png 即可更换背景
      Image($r('app.media.page_bg'))
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)
      // 半透明蒙版，保证卡片与文字可读
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#F4F7FCCC')

      Column() {
        Row() {
          Column() {
            Text("我的空间方案")
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor('#1F2937')
            Text("布置、调整并管理你的空间布局")
              .fontSize(12)
              .fontColor('#6B7280')
              .margin({ top: 2 })
          }
          .alignItems(HorizontalAlign.Start)
          Blank()
          Button("导入方案")
            .size({ width: 96, height: 38 })
            .fontSize(13)
            .borderRadius(10)
            .backgroundColor("#FFFFFF")
            .fontColor("#333333")
            .border({ width: 1, color: '#E5EAF2' })
            .margin({ right: 10 })
            .onClick(() => {
              this.importError = "";
              this.importDraft = "";
              this.showImport = true;
            })
          Button("新建方案")
            .size({ width: 96, height: 38 })
            .fontSize(13)
            .borderRadius(10)
            .backgroundColor('#2F6BFF')
            .fontColor('#FFFFFF')
            .onClick(() => this.onCreateClick())
        }
        .width("100%")
        .margin({ bottom: this.exportTip.length > 0 ? 4 : 12 })

        if (this.exportTip.length > 0) {
          Text(this.exportTip)
            .fontSize(12)
            .fontColor("#2E9E5B")
            .width("100%")
            .margin({ bottom: 12 })
        }

        if (this.showCreate) {
          Column() {
            Text("方案名称")
              .fontSize(14)
              .fontColor('#1F2937')
              .alignSelf(ItemAlign.Start)
            TextInput({ text: this.newName, placeholder: "请输入方案名称" })
              .margin({ top: 6, bottom: 6 })
              .onChange((v: string) => {
                this.newName = v;
                this.nameError = "";
              })
            if (this.nameError.length > 0) {
              Text(this.nameError)
                .fontSize(12)
                .fontColor("#E5484D")
                .alignSelf(ItemAlign.Start)
            }
            Row() {
              Text("选择底图：")
                .fontSize(14)
                .fontColor('#333333')
              ForEach(BG_TYPES, (bg: BgType) => {
                Row() {
                  Radio({ value: bg, group: "bgGroup" })
                    .checked(this.selectBg === bg)
                    .onChange(() => { this.selectBg = bg; })
                  Text(getBgMeta(bg).label)
                    .fontSize(14)
                }
                .margin({ right: 16 })
              })
            }
            .margin({ top: 8 })
            Row() {
              Button("确认创建")
                .size({ width: 110, height: 38 })
                .borderRadius(10)
                .backgroundColor('#2F6BFF')
                .fontColor('#FFFFFF')
                .margin({ right: 12 })
                .onClick(() => this.createScheme())
              Button("取消")
                .size({ width: 110, height: 38 })
                .borderRadius(10)
                .backgroundColor("#FFFFFF")
                .fontColor("#333333")
                .border({ width: 1, color: '#E5EAF2' })
                .onClick(() => {
                  this.showCreate = false;
                  this.nameError = "";
                  this.newName = "";
                })
            }
            .margin({ top: 12 })
          }
          .padding(16)
          .backgroundColor("#FFFFFF")
          .borderRadius(16)
          .border({ width: 1, color: '#EDF1F7' })
          .margin({ bottom: 12 })
        }

        if (this.showImport) {
          Column() {
            Text("导入方案 JSON")
              .fontSize(14)
              .fontColor('#1F2937')
              .alignSelf(ItemAlign.Start)
            TextArea({ text: this.importDraft, placeholder: "长按输入框粘贴此前导出的方案 JSON（单个方案或方案数组均可）" })
              .height(120)
              .margin({ top: 6, bottom: 6 })
              .onChange((v: string) => {
                this.importDraft = v;
                this.importError = "";
              })
            if (this.importError.length > 0) {
              Text(this.importError)
                .fontSize(12)
                .fontColor("#E5484D")
                .alignSelf(ItemAlign.Start)
            }
            Row() {
              Button("确认导入")
                .size({ width: 110, height: 38 })
                .borderRadius(10)
                .backgroundColor('#2F6BFF')
                .fontColor('#FFFFFF')
                .margin({ right: 12 })
                .onClick(() => this.confirmImport())
              Button("取消")
                .size({ width: 110, height: 38 })
                .borderRadius(10)
                .backgroundColor("#FFFFFF")
                .fontColor("#333333")
                .border({ width: 1, color: '#E5EAF2' })
                .onClick(() => {
                  this.showImport = false;
                  this.importDraft = "";
                  this.importError = "";
                })
            }
            .margin({ top: 12 })
          }
          .padding(16)
          .backgroundColor("#FFFFFF")
          .borderRadius(16)
          .border({ width: 1, color: '#EDF1F7' })
          .margin({ bottom: 12 })
        }

        if (this.showRename) {
          Column() {
            Text("重命名方案")
              .fontSize(14)
              .fontColor('#1F2937')
              .alignSelf(ItemAlign.Start)
            TextInput({ text: this.renameName, placeholder: "请输入方案名称" })
              .margin({ top: 6, bottom: 6 })
              .onChange((v: string) => {
                this.renameName = v;
                this.renameError = "";
              })
            if (this.renameError.length > 0) {
              Text(this.renameError)
                .fontSize(12)
                .fontColor("#E5484D")
                .alignSelf(ItemAlign.Start)
            }
            Row() {
              Button("确认改名")
                .size({ width: 110, height: 38 })
                .borderRadius(10)
                .backgroundColor('#2F6BFF')
                .fontColor('#FFFFFF')
                .margin({ right: 12 })
                .onClick(() => this.confirmRename())
              Button("取消")
                .size({ width: 110, height: 38 })
                .borderRadius(10)
                .backgroundColor("#FFFFFF")
                .fontColor("#333333")
                .border({ width: 1, color: '#E5EAF2' })
                .onClick(() => this.cancelRename())
            }
            .margin({ top: 12 })
          }
          .padding(16)
          .backgroundColor("#FFFFFF")
          .borderRadius(16)
          .border({ width: 1, color: '#EDF1F7' })
          .margin({ bottom: 12 })
        }

        if (this.schemeList.length === 0) {
          Column() {
            Text("📐")
              .fontSize(40)
              .margin({ bottom: 8 })
            Text("还没有布置方案")
              .fontSize(16)
              .fontColor('#6B7280')
            Text("点击“新建方案”开始布置宿舍或展位")
              .fontSize(13)
              .fontColor('#9CA3AF')
              .margin({ top: 6 })
          }
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          Scroll() {
            Column() {
              ForEach(this.schemeList, (scheme: LayoutScheme) => {
                this.SchemeItem(scheme)
              }, (scheme: LayoutScheme) => `${scheme.id}#${scheme.name}#${scheme.updateTime}`)
            }
            .width("100%")
          }
          .layoutWeight(1)
        }
      }
      .width("100%")
      .height("100%")
      .padding(16)
    }
    .width("100%")
    .height("100%")
  }
}
