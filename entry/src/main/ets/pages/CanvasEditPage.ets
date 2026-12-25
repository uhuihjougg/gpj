import router from '@ohos.router';
import type { Item, ItemStatus, ItemType, LayoutScheme, Room, SchemeParams } from '../model/SpaceModel';
import {
  CANVAS_H,
  CANVAS_W,
  DEFAULT_X,
  DEFAULT_Y,
  DEFAULT_ROOM_NAME,
  ROOM_W,
  ROOM_H,
  ROOM_WALL,
  MIN_SIZE,
  getItemMeta,
  getBgMeta,
  ITEM_TYPES
} from '../model/SpaceModel';
import {
  clamp,
  clampItemToCanvas,
  genId,
  isOutOfBounds,
  normalizeAngle,
  scaledItem
} from '../utils/Geometry';
import { historyManager } from '../manager/HistoryManager';
import { buildConflictReport, loadSchemes, saveSchemes, validateRoomName } from '../manager/SchemeRepository';

/** 拖动起点坐标：手势开始时物件 / 房间的原始位置 */
interface PanStartPoint {
  sx: number;
  sy: number;
}

/** 缩放手柄拖拽起点：记录被拖角与手势开始时的原始矩形 */
interface ResizeStart {
  corner: string;
  rx: number;
  ry: number;
  rw: number;
  rh: number;
}

/** 房间允许的最小宽 / 高（逻辑单位） */
const ROOM_MIN: number = 100;

/**
 * 画布编辑页：在二维画布上添加、选中、拖动、缩放、旋转、删除物件与房间区域，
 * 实时检测边界越界与重叠，支持撤销 / 重做，并把方案持久化保存。
 */
@Entry
@Component
struct CanvasEditPage {
  @State scheme: LayoutScheme | null = null;
  @State itemList: Item[] = [];
  @State roomList: Room[] = [];
  @State selectedId: string | null = null;
  @State selectedKind: "item" | "room" | null = null;
  @State conflictTip: string = "";
  @State conflictHas: boolean = false;
  /** 纯布局冲突（越界 / 重叠），仅用于保存拦截；操作类提示不置位 */
  @State layoutConflict: boolean = false;

  /** 房间命名弹窗状态 */
  @State showRoomDialog: boolean = false;
  @State roomDraft: string = "";
  @State roomNameError: string = "";
  @State editingRoomId: string | null = null;

  private schemeId: string = "";
  private panActive: boolean = false;
  /** 拖动起点：对象 id → 手势开始时的坐标（用于把相对偏移换算成目标坐标） */
  private panStart: Map<string, PanStartPoint> = new Map();
  /** 缩放手柄拖拽状态：起点矩形 */
  private resizeActive: boolean = false;
  private resizeStart: ResizeStart | null = null;
  private gridContext: CanvasRenderingContext2D =
    new CanvasRenderingContext2D(new RenderingContextSettings(true));

  async aboutToAppear(): Promise<void> {
    const params = router.getParams() as SchemeParams;
    this.schemeId = params && params.schemeId ? params.schemeId : "";
    const all: LayoutScheme[] = await loadSchemes();
    this.scheme = all.find(s => s.id === this.schemeId) ?? null;
    if (this.scheme) {
      this.itemList = this.scheme.itemList;
      this.roomList = this.scheme.rooms;
      historyManager.reset(this.schemeId);
    }
    this.refreshConflict();
  }

  private getSelectedItem(): Item | undefined {
    return this.itemList.find(i => i.id === this.selectedId);
  }

  private getSelectedRoom(): Room | undefined {
    return this.roomList.find(r => r.id === this.selectedId);
  }

  /** 取选中物件；未选中时在状态条给出提示，避免编辑按钮静默无响应 */
  private requireSelected(): Item | undefined {
    const it = this.getSelectedItem();
    if (!it && this.scheme) {
      this.conflictTip = "请先点击画布中的物件或房间，再进行编辑";
      this.conflictHas = true;
    }
    return it;
  }

  /** 判断当前选中物件是否已锁定（供工具条按钮文案使用） */
  private isSelectedLocked(): boolean {
    const it = this.getSelectedItem();
    return it !== undefined && it.locked;
  }

  /** 锁定物件时给出提示，禁止继续编辑 */
  private warnLocked(): void {
    this.conflictTip = "该物件已锁定，点击“解锁”后再移动 / 缩放 / 旋转 / 删除";
    this.conflictHas = true;
  }

  /** 切换选中物件的锁定 / 解锁状态 */
  private toggleLockSelected(): void {
    const it = this.requireSelected();
    if (!it || !this.scheme) {
      return;
    }
    historyManager.save(this.schemeId, this.itemList);
    const next: Item = this.withItem(it, it.x, it.y, it.width, it.height, it.rotate);
    next.locked = !it.locked;
    this.applyList(this.itemList.map(i => i.id === next.id ? next : i));
  }

  /** 切换选中物件的水平翻转（左右镜像）；锁定物件禁止翻转 */
  private toggleFlipSelected(): void {
    const it = this.requireSelected();
    if (!it || !this.scheme) {
      return;
    }
    if (it.locked) {
      this.warnLocked();
      return;
    }
    historyManager.save(this.schemeId, this.itemList);
    const next: Item = this.withItem(it, it.x, it.y, it.width, it.height, it.rotate);
    next.flipX = !it.flipX;
    this.applyList(this.itemList.map(i => i.id === next.id ? next : i));
  }

  /** 逐字段复制物件并替换坐标 / 尺寸 / 旋转（ArkTS 不支持对象展开） */
  private withItem(src: Item, x: number, y: number, width: number, height: number, rotate: number): Item {
    return {
      id: src.id,
      type: src.type,
      x: x,
      y: y,
      width: width,
      height: height,
      rotate: rotate,
      locked: src.locked,
      flipX: src.flipX
    };
  }

  /** 逐字段复制房间并替换坐标 / 尺寸 */
  private withRoom(src: Room, x: number, y: number, width: number, height: number): Room {
    return {
      id: src.id,
      name: src.name,
      x: x,
      y: y,
      width: width,
      height: height
    };
  }

  private applyList(list: Item[]): void {
    if (!this.scheme) {
      return;
    }
    this.itemList = list;
    const old = this.scheme;
    this.scheme = {
      id: old.id,
      name: old.name,
      bgType: old.bgType,
      itemList: list,
      rooms: this.roomList,
      createTime: old.createTime,
      updateTime: old.updateTime
    };
    this.refreshConflict();
  }

  private applyRooms(list: Room[]): void {
    if (!this.scheme) {
      return;
    }
    this.roomList = list;
    const old = this.scheme;
    this.scheme = {
      id: old.id,
      name: old.name,
      bgType: old.bgType,
      itemList: this.itemList,
      rooms: list,
      createTime: old.createTime,
      updateTime: old.updateTime
    };
    this.refreshConflict();
  }

  /** 把当前内存中的方案写回持久化存储（仅“保存”动作调用，编辑过程不落盘） */
  private async writeToStorage(): Promise<void> {
    if (!this.scheme) {
      return;
    }
    const old = this.scheme;
    const current: LayoutScheme = {
      id: old.id,
      name: old.name,
      bgType: old.bgType,
      itemList: this.itemList,
      rooms: this.roomList,
      createTime: old.createTime,
      updateTime: new Date().toLocaleString()
    };
    this.scheme = current;
    const all: LayoutScheme[] = await loadSchemes();
    const idx: number = all.findIndex(s => s.id === this.schemeId);
    if (idx >= 0) {
      all[idx] = current;
    } else {
      all.push(current);
    }
    await saveSchemes(all);
  }

  /** 点击“保存”：存在越界 / 重叠时拦截、不落盘；无冲突才写入存储。返回不被拦截 */
  private async saveScheme(): Promise<void> {
    if (!this.scheme) {
      return;
    }
    this.refreshConflict();
    if (this.layoutConflict) {
      AlertDialog.show({
        message: `当前布局存在冲突（${this.conflictTip.replace("冲突：", "")}），请先把物件移回界内或消除重叠后再保存；也可以直接返回列表放弃本次修改。`,
        primaryButton: {
          value: "知道了",
          action: () => {}
        }
      });
      return;
    }
    await this.writeToStorage();
    this.conflictTip = "布局正常，已保存";
    this.conflictHas = false;
    this.layoutConflict = false;
  }

  private refreshConflict(): void {
    if (!this.scheme) {
      this.conflictTip = "";
      this.conflictHas = false;
      this.layoutConflict = false;
      return;
    }
    const report = buildConflictReport(this.scheme);
    this.conflictHas = report.hasConflict;
    this.layoutConflict = report.hasConflict;
    if (!report.hasConflict) {
      this.conflictTip = "布局正常：无越界、无重叠";
    } else {
      const parts: string[] = [];
      if (report.outOfBoundsIds.length > 0) {
        parts.push(`${report.outOfBoundsIds.length} 个物件越出边界`);
      }
      if (report.overlapPairs.length > 0) {
        parts.push(`${report.overlapPairs.length} 处物件重叠`);
      }
      this.conflictTip = "冲突：" + parts.join("，");
    }
  }

  /** 在 Canvas 背景上绘制辅助网格线，便于对齐摆放 */
  private drawGrid(): void {
    const ctx = this.gridContext;
    ctx.clearRect(0, 0, CANVAS_W, CANVAS_H);
    ctx.strokeStyle = "#E6ECF2";
    ctx.lineWidth = 1;
    const step = 40;
    for (let x = step; x < CANVAS_W; x += step) {
      ctx.beginPath();
      ctx.moveTo(x, 0);
      ctx.lineTo(x, CANVAS_H);
      ctx.stroke();
    }
    for (let y = step; y < CANVAS_H; y += step) {
      ctx.beginPath();
      ctx.moveTo(0, y);
      ctx.lineTo(CANVAS_W, y);
      ctx.stroke();
    }
  }

  private getItemStatus(item: Item): ItemStatus {
    const out: boolean = isOutOfBounds(item, CANVAS_W, CANVAS_H);
    let overlap: boolean = false;
    if (this.scheme) {
      const report = buildConflictReport(this.scheme);
      overlap = report.overlapPairs.some(pair => pair[0] === item.id || pair[1] === item.id);
    }
    return { outOfBounds: out, overlap };
  }

  /** 物件描边颜色：选中蓝 > 越界橙 > 重叠红 > 锁定灰 > 默认灰 */
  private itemStroke(item: Item): string {
    const st: ItemStatus = this.getItemStatus(item);
    if (this.selectedId === item.id && this.selectedKind === "item") {
      return "#0077FF";
    }
    if (st.outOfBounds) {
      return "#FF9500";
    }
    if (st.overlap) {
      return "#FF3B30";
    }
    if (item.locked) {
      return "#9AA0A6";
    }
    return "#666666";
  }

  /** 从物件面板添加一个物件 */
  private addItem(type: ItemType): void {
    if (!this.scheme) {
      return;
    }
    historyManager.save(this.schemeId, this.itemList);
    const meta = getItemMeta(type);
    const item: Item = {
      id: genId(),
      type,
      x: DEFAULT_X,
      y: DEFAULT_Y,
      width: meta.defaultWidth,
      height: meta.defaultHeight,
      rotate: 0,
      locked: false,
      flipX: false
    };
    this.applyList([...this.itemList, item]);
    this.selectedId = item.id;
    this.selectedKind = "item";
  }

  private onTapItem(id: string): void {
    this.selectedId = id;
    this.selectedKind = "item";
  }

  private onTapRoom(id: string): void {
    this.selectedId = id;
    this.selectedKind = "room";
  }

  private deleteSelected(): void {
    if (this.selectedKind === "room") {
      this.deleteRoom();
      return;
    }
    if (!this.scheme || this.selectedId === null) {
      this.requireSelected();
      return;
    }
    const it = this.getSelectedItem();
    if (it && it.locked) {
      this.warnLocked();
      return;
    }
    historyManager.save(this.schemeId, this.itemList);
    this.applyList(this.itemList.filter(i => i.id !== this.selectedId));
    this.selectedId = null;
    this.selectedKind = null;
  }

  private deleteRoom(): void {
    if (this.selectedId === null) {
      return;
    }
    this.applyRooms(this.roomList.filter(r => r.id !== this.selectedId));
    this.selectedId = null;
    this.selectedKind = null;
  }

  /** 二次确认后清空画布：移除全部物件与房间；物件清空前入撤销栈可撤销恢复，房间不可撤销 */
  private confirmClearCanvas(): void {
    const itemCount: number = this.itemList.length;
    const roomCount: number = this.roomList.length;
    if (itemCount === 0 && roomCount === 0) {
      return;
    }
    AlertDialog.show({
      message: `确定清空画布吗？将移除 ${itemCount} 件物件、${roomCount} 个房间；物件可通过撤销恢复，房间不可撤销。`,
      primaryButton: {
        value: "取消",
        action: () => {}
      },
      secondaryButton: {
        value: "清空",
        fontColor: "#FF3B30",
        action: () => {
          historyManager.save(this.schemeId, this.itemList);
          this.applyList([]);
          this.applyRooms([]);
          this.selectedId = null;
          this.selectedKind = null;
        }
      }
    });
  }

  private rotateSelected(delta: number): void {
    if (this.selectedKind !== "item") {
      this.requireSelected();
      return;
    }
    const it = this.requireSelected();
    if (!it || !this.scheme) {
      return;
    }
    if (it.locked) {
      this.warnLocked();
      return;
    }
    historyManager.save(this.schemeId, this.itemList);
    const next: Item = this.withItem(it, it.x, it.y, it.width, it.height, normalizeAngle(it.rotate + delta));
    this.applyList(this.itemList.map(i => i.id === next.id ? next : i));
  }

  private scaleSelected(factor: number): void {
    if (this.selectedKind === "room") {
      this.scaleRoom(factor);
      return;
    }
    const it = this.requireSelected();
    if (!it || !this.scheme) {
      return;
    }
    if (it.locked) {
      this.warnLocked();
      return;
    }
    historyManager.save(this.schemeId, this.itemList);
    const next: Item = scaledItem(it, factor, CANVAS_W, CANVAS_H);
    this.applyList(this.itemList.map(i => i.id === next.id ? next : i));
  }

  /** 把选中对象钳制回画布内 */
  private clampSelected(): void {
    if (this.selectedKind === "room") {
      this.clampRoom();
      return;
    }
    const it = this.requireSelected();
    if (!it || !this.scheme) {
      return;
    }
    historyManager.save(this.schemeId, this.itemList);
    const next: Item = clampItemToCanvas(it, CANVAS_W, CANVAS_H);
    this.applyList(this.itemList.map(i => i.id === next.id ? next : i));
  }

  /** 按比例缩放选中房间，尺寸不小于 ROOM_MIN、不超出画布 */
  private scaleRoom(factor: number): void {
    const r = this.getSelectedRoom();
    if (!r) {
      return;
    }
    const width: number = clamp(r.width * factor, ROOM_MIN, CANVAS_W);
    const height: number = clamp(r.height * factor, ROOM_MIN, CANVAS_H);
    const x: number = clamp(r.x, 0, Math.max(0, CANVAS_W - width));
    const y: number = clamp(r.y, 0, Math.max(0, CANVAS_H - height));
    const next: Room = this.withRoom(r, x, y, width, height);
    this.applyRooms(this.roomList.map(room => room.id === r.id ? next : room));
  }

  /** 把选中房间钳制回画布内 */
  private clampRoom(): void {
    const r = this.getSelectedRoom();
    if (!r) {
      return;
    }
    const x: number = clamp(r.x, 0, Math.max(0, CANVAS_W - r.width));
    const y: number = clamp(r.y, 0, Math.max(0, CANVAS_H - r.height));
    const next: Room = this.withRoom(r, x, y, r.width, r.height);
    this.applyRooms(this.roomList.map(room => room.id === r.id ? next : room));
  }

  private onPanStart(id: string, x: number, y: number): void {
    this.panStart.set(id, { sx: x, sy: y });
    if (!this.panActive) {
      historyManager.save(this.schemeId, this.itemList);
      this.panActive = true;
    }
  }

  private onPanMoveTo(id: string, offsetX: number, offsetY: number): void {
    if (!this.scheme) {
      return;
    }
    const it = this.itemList.find(i => i.id === id);
    if (!it || it.locked) {
      return;
    }
    const start: PanStartPoint | undefined = this.panStart.get(id);
    const sx: number = start ? start.sx : it.x;
    const sy: number = start ? start.sy : it.y;
    const next: Item = this.withItem(it, sx + offsetX, sy + offsetY, it.width, it.height, it.rotate);
    this.applyList(this.itemList.map(i => i.id === id ? next : i));
  }

  private onRoomPanMoveTo(id: string, offsetX: number, offsetY: number): void {
    const r = this.roomList.find(room => room.id === id);
    if (!r) {
      return;
    }
    const start: PanStartPoint | undefined = this.panStart.get(id);
    const sx: number = start ? start.sx : r.x;
    const sy: number = start ? start.sy : r.y;
    const x: number = clamp(sx + offsetX, 0, Math.max(0, CANVAS_W - r.width));
    const y: number = clamp(sy + offsetY, 0, Math.max(0, CANVAS_H - r.height));
    const next: Room = this.withRoom(r, x, y, r.width, r.height);
    this.applyRooms(this.roomList.map(room => room.id === id ? next : room));
  }

  private onPanEnd(): void {
    this.panActive = false;
    this.panStart.clear();
  }

  private onPinch(id: string, scale: number): void {
    if (!this.scheme || scale <= 0) {
      return;
    }
    const it = this.itemList.find(i => i.id === id);
    if (!it || it.locked) {
      return;
    }
    const next: Item = scaledItem(it, scale, CANVAS_W, CANVAS_H);
    this.applyList(this.itemList.map(i => i.id === id ? next : i));
  }

  private onRotate(id: string, angle: number): void {
    if (!this.scheme) {
      return;
    }
    const it = this.itemList.find(i => i.id === id);
    if (!it || it.locked) {
      return;
    }
    const next: Item = this.withItem(it, it.x, it.y, it.width, it.height, normalizeAngle(it.rotate + angle * 0.2));
    this.applyList(this.itemList.map(i => i.id === id ? next : i));
  }

  /** 记录手柄拖拽起点；物件缩放入撤销栈，房间缩放保持与现有取舍一致 */
  private onResizeStart(id: string, kind: "item" | "room", corner: string,
    x: number, y: number, w: number, h: number): void {
    this.resizeStart = { corner, rx: x, ry: y, rw: w, rh: h };
    if (!this.resizeActive) {
      if (kind === "item") {
        historyManager.save(this.schemeId, this.itemList);
      }
      this.resizeActive = true;
    }
  }

  /** 按被拖角计算新宽高并钳制（左 / 上边保持原始位置，宽高不小于最小限制、不出画布） */
  private onResizeMoveItem(id: string, dx: number, dy: number): void {
    if (!this.resizeStart) {
      return;
    }
    const it = this.itemList.find(i => i.id === id);
    if (!it || it.locked) {
      return;
    }
    const st = this.resizeStart;
    let w: number = st.rw;
    let h: number = st.rh;
    if (st.corner === "se") {
      w = st.rw + dx;
      h = st.rh + dy;
    } else if (st.corner === "sw") {
      w = st.rw - dx;
      h = st.rh + dy;
    } else if (st.corner === "ne") {
      w = st.rw + dx;
      h = st.rh - dy;
    } else {
      w = st.rw - dx;
      h = st.rh - dy;
    }
    w = clamp(w, MIN_SIZE, CANVAS_W);
    h = clamp(h, MIN_SIZE, CANVAS_H);
    const x: number = clamp(st.rx, 0, Math.max(0, CANVAS_W - w));
    const y: number = clamp(st.ry, 0, Math.max(0, CANVAS_H - h));
    const next: Item = this.withItem(it, x, y, w, h, it.rotate);
    this.applyList(this.itemList.map(i => i.id === id ? next : i));
  }

  private onResizeMoveRoom(id: string, dx: number, dy: number): void {
    if (!this.resizeStart) {
      return;
    }
    const r = this.roomList.find(room => room.id === id);
    if (!r) {
      return;
    }
    const st = this.resizeStart;
    let w: number = st.rw;
    let h: number = st.rh;
    if (st.corner === "se") {
      w = st.rw + dx;
      h = st.rh + dy;
    } else if (st.corner === "sw") {
      w = st.rw - dx;
      h = st.rh + dy;
    } else if (st.corner === "ne") {
      w = st.rw + dx;
      h = st.rh - dy;
    } else {
      w = st.rw - dx;
      h = st.rh - dy;
    }
    w = clamp(w, ROOM_MIN, CANVAS_W);
    h = clamp(h, ROOM_MIN, CANVAS_H);
    const x: number = clamp(st.rx, 0, Math.max(0, CANVAS_W - w));
    const y: number = clamp(st.ry, 0, Math.max(0, CANVAS_H - h));
    const next: Room = this.withRoom(r, x, y, w, h);
    this.applyRooms(this.roomList.map(room => room.id === id ? next : room));
  }

  private onResizeEnd(): void {
    this.resizeActive = false;
    this.resizeStart = null;
  }

  /** 打开新建房间命名弹窗 */
  private openNewRoomDialog(): void {
    this.editingRoomId = null;
    this.roomDraft = DEFAULT_ROOM_NAME;
    this.roomNameError = "";
    this.showRoomDialog = true;
  }

  /** 打开选中房间的重命名弹窗 */
  private openRenameRoomDialog(): void {
    const r = this.getSelectedRoom();
    if (!r) {
      return;
    }
    this.editingRoomId = r.id;
    this.roomDraft = r.name;
    this.roomNameError = "";
    this.showRoomDialog = true;
  }

  /** 确认房间命名：新建或改名 */
  private confirmRoomDialog(): void {
    const check = validateRoomName(this.roomDraft, this.roomList, this.editingRoomId ?? undefined);
    if (!check.ok) {
      this.roomNameError = check.reason;
      return;
    }
    const name: string = this.roomDraft.trim();
    if (this.editingRoomId === null) {
      const room: Room = {
        id: genId(),
        name,
        x: DEFAULT_X,
        y: DEFAULT_Y,
        width: ROOM_W,
        height: ROOM_H
      };
      this.applyRooms([...this.roomList, room]);
      this.selectedId = room.id;
      this.selectedKind = "room";
    } else {
      const next: Room | undefined = this.roomList.find(room => room.id === this.editingRoomId);
      if (next) {
        const renamed: Room = this.withRoom(next, next.x, next.y, next.width, next.height);
        renamed.name = name;
        this.applyRooms(this.roomList.map(room => room.id === this.editingRoomId ? renamed : room));
      }
    }
    this.showRoomDialog = false;
    this.roomDraft = "";
    this.roomNameError = "";
  }

  private doUndo(): void {
    if (!this.scheme) {
      return;
    }
    const res = historyManager.undo(this.schemeId, this.itemList);
    if (res) {
      this.applyList(res);
      this.selectedId = null;
      this.selectedKind = null;
    }
  }

  private doRedo(): void {
    if (!this.scheme) {
      return;
    }
    const res = historyManager.redo(this.schemeId, this.itemList);
    if (res) {
      this.applyList(res);
      this.selectedId = null;
      this.selectedKind = null;
    }
  }

  build() {
    Stack() {
      Column() {
        if (this.scheme === null) {
          Column() {
            Text("方案不存在或已被删除")
              .fontSize(18)
              .fontColor("#666666")
            Button("返回列表")
              .margin({ top: 16 })
              .onClick(() => router.back())
          }
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          // 顶部栏
          Row() {
            Button("返回")
              .size({ width: 68, height: 36 })
              .fontSize(13)
              .borderRadius(10)
              .backgroundColor('#FFFFFF')
              .fontColor('#333333')
              .border({ width: 1, color: '#E5EAF2' })
              .onClick(() => router.back())
            Text(this.scheme.name)
              .layoutWeight(1)
              .textAlign(TextAlign.Center)
              .fontSize(18)
              .fontWeight(FontWeight.Medium)
              .fontColor('#1F2937')
            Button("保存")
              .size({ width: 68, height: 36 })
              .fontSize(13)
              .borderRadius(10)
              .backgroundColor('#2F6BFF')
              .fontColor('#FFFFFF')
              .onClick(() => this.saveScheme())
          }
          .width("100%")
          .margin({ bottom: 8 })

          // 冲突状态条
          Text(this.conflictTip)
            .fontSize(13)
            .fontColor(this.conflictHas ? "#FF3B30" : "#2E9E5B")
            .width("100%")
            .padding({ left: 8, right: 8, top: 6, bottom: 6 })
            .backgroundColor(this.conflictHas ? "#FDECEA" : "#EAF6EF")
            .borderRadius(8)
            .margin({ bottom: 8 })

          // 编辑工具条
          Scroll() {
            Row() {
              Button("撤销")
                .size({ width: 64, height: 34 }).fontSize(12)
                .borderRadius(10)
                .backgroundColor('#F2F5FA').fontColor('#1F2937')
                .enabled(historyManager.canUndo(this.schemeId))
                .margin({ right: 8 })
                .onClick(() => this.doUndo())
              Button("重做")
                .size({ width: 64, height: 34 }).fontSize(12)
                .borderRadius(10)
                .backgroundColor('#F2F5FA').fontColor('#1F2937')
                .enabled(historyManager.canRedo(this.schemeId))
                .margin({ right: 8 })
                .onClick(() => this.doRedo())
              Button("左旋")
                .size({ width: 64, height: 34 }).fontSize(12)
                .borderRadius(10)
                .backgroundColor('#F2F5FA').fontColor('#1F2937')
                .enabled(this.selectedKind === "item")
                .margin({ right: 8 })
                .onClick(() => this.rotateSelected(-15))
              Button("右旋")
                .size({ width: 64, height: 34 }).fontSize(12)
                .borderRadius(10)
                .backgroundColor('#F2F5FA').fontColor('#1F2937')
                .enabled(this.selectedKind === "item")
                .margin({ right: 8 })
                .onClick(() => this.rotateSelected(15))
              Button("放大")
                .size({ width: 64, height: 34 }).fontSize(12)
                .borderRadius(10)
                .backgroundColor('#F2F5FA').fontColor('#1F2937')
                .enabled(this.selectedKind !== null)
                .margin({ right: 8 })
                .onClick(() => this.scaleSelected(1.1))
              Button("缩小")
                .size({ width: 64, height: 34 }).fontSize(12)
                .borderRadius(10)
                .backgroundColor('#F2F5FA').fontColor('#1F2937')
                .enabled(this.selectedKind !== null)
                .margin({ right: 8 })
                .onClick(() => this.scaleSelected(0.9))
              Button("回界")
                .size({ width: 64, height: 34 }).fontSize(12)
                .borderRadius(10)
                .backgroundColor('#F2F5FA').fontColor('#1F2937')
                .enabled(this.selectedKind !== null)
                .margin({ right: 8 })
                .onClick(() => this.clampSelected())
              Button(this.isSelectedLocked() ? "解锁" : "锁定")
                .size({ width: 64, height: 34 }).fontSize(12)
                .borderRadius(10)
                .backgroundColor('#F2F5FA').fontColor('#1F2937')
                .enabled(this.selectedKind === "item")
                .margin({ right: 8 })
                .onClick(() => this.toggleLockSelected())
              Button("翻转")
                .size({ width: 64, height: 34 }).fontSize(12)
                .borderRadius(10)
                .backgroundColor('#F2F5FA').fontColor('#1F2937')
                .enabled(this.selectedKind === "item")
                .margin({ right: 8 })
                .onClick(() => this.toggleFlipSelected())
              Button("重命名")
                .size({ width: 64, height: 34 }).fontSize(12)
                .borderRadius(10)
                .backgroundColor('#F2F5FA').fontColor('#1F2937')
                .enabled(this.selectedKind === "room")
                .margin({ right: 8 })
                .onClick(() => this.openRenameRoomDialog())
              Button("删除")
                .size({ width: 64, height: 34 }).fontSize(12)
                .borderRadius(10)
                .backgroundColor('#FDECEC').fontColor('#E5484D')
                .enabled(this.selectedKind !== null)
                .margin({ right: 8 })
                .onClick(() => this.deleteSelected())
              Button("清空")
                .size({ width: 64, height: 34 }).fontSize(12)
                .borderRadius(10)
                .backgroundColor('#FDECEC').fontColor('#E5484D')
                .enabled(this.itemList.length + this.roomList.length > 0)
                .margin({ right: 8 })
                .onClick(() => this.confirmClearCanvas())
            }
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .backgroundColor('#FFFFFF')
          .borderRadius(14)
          .padding({ left: 10, right: 10, top: 8, bottom: 8 })
          .margin({ bottom: 8 })

          // 物件面板
          Scroll() {
            Row() {
              ForEach(ITEM_TYPES, (type: ItemType) => {
                Column() {
                  Rect()
                    .width(34)
                    .height(34)
                    .fill(getItemMeta(type).fillColor)
                    .stroke(getItemMeta(type).strokeColor)
                    .strokeWidth(1)
                  Text(getItemMeta(type).label)
                    .fontSize(12)
                    .margin({ top: 4 })
                }
                .width(64)
                .padding(6)
                .margin({ right: 8 })
                .backgroundColor("#FFFFFF")
                .borderRadius(10)
                .onClick(() => this.addItem(type))
              })
              // 新建房间入口
              Column() {
                Rect()
                  .width(34)
                  .height(34)
                  .fill("#EEF2F7")
                  .stroke("#5A6472")
                  .strokeWidth(1)
                Text("房间")
                  .fontSize(12)
                  .margin({ top: 4 })
              }
              .width(64)
              .padding(6)
              .margin({ right: 8 })
              .backgroundColor("#FFFFFF")
              .borderRadius(10)
              .onClick(() => this.openNewRoomDialog())
            }
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .margin({ bottom: 8 })

          // 画布区（固定尺寸，不使用外层 Scroll，避免滚动手势拦截物件拖动）
          Stack() {
            Rect()
              .width(CANVAS_W)
              .height(CANVAS_H)
              .fill(getBgMeta(this.scheme.bgType).fillColor)
            Canvas(this.gridContext)
              .width(CANVAS_W)
              .height(CANVAS_H)
              .onReady(() => this.drawGrid())

            // 房间区域（底层）
            ForEach(this.roomList, (room: Room) => {
              Stack() {
                Stack() {
                  Rect()
                    .width(room.width)
                    .height(room.height)
                    .fill("#EEF2F7")
                    .stroke(this.selectedId === room.id && this.selectedKind === "room" ? "#0077FF" : "#5A6472")
                    .strokeWidth(ROOM_WALL)
                  Text(room.name)
                    .fontSize(13)
                    .fontColor("#334155")
                    .fontWeight(FontWeight.Medium)
                    .maxLines(1)
                    .textAlign(TextAlign.Center)
                    .margin({ top: 8 })
                }
                .width(room.width)
                .height(room.height)
                .gesture(PanGesture()
                  .onActionStart(() => this.onPanStart(room.id, room.x, room.y))
                  .onActionUpdate((event: GestureEvent) => this.onRoomPanMoveTo(room.id, event.offsetX, event.offsetY))
                  .onActionEnd(() => this.onPanEnd()))

                // 选中房间时显示四角缩放手柄
                if (this.selectedId === room.id && this.selectedKind === "room") {
                  Rect()
                    .size({ width: 10, height: 10 })
                    .fill("#FFFFFF").stroke("#0077FF").strokeWidth(1.5)
                    .position({ x: -5, y: -5 })
                    .gesture(PanGesture()
                      .onActionStart(() => this.onResizeStart(room.id, "room", "nw", room.x, room.y, room.width, room.height))
                      .onActionUpdate((event: GestureEvent) => this.onResizeMoveRoom(room.id, event.offsetX, event.offsetY))
                      .onActionEnd(() => this.onResizeEnd()))
                  Rect()
                    .size({ width: 10, height: 10 })
                    .fill("#FFFFFF").stroke("#0077FF").strokeWidth(1.5)
                    .position({ x: room.width - 5, y: -5 })
                    .gesture(PanGesture()
                      .onActionStart(() => this.onResizeStart(room.id, "room", "ne", room.x, room.y, room.width, room.height))
                      .onActionUpdate((event: GestureEvent) => this.onResizeMoveRoom(room.id, event.offsetX, event.offsetY))
                      .onActionEnd(() => this.onResizeEnd()))
                  Rect()
                    .size({ width: 10, height: 10 })
                    .fill("#FFFFFF").stroke("#0077FF").strokeWidth(1.5)
                    .position({ x: -5, y: room.height - 5 })
                    .gesture(PanGesture()
                      .onActionStart(() => this.onResizeStart(room.id, "room", "sw", room.x, room.y, room.width, room.height))
                      .onActionUpdate((event: GestureEvent) => this.onResizeMoveRoom(room.id, event.offsetX, event.offsetY))
                      .onActionEnd(() => this.onResizeEnd()))
                  Rect()
                    .size({ width: 10, height: 10 })
                    .fill("#FFFFFF").stroke("#0077FF").strokeWidth(1.5)
                    .position({ x: room.width - 5, y: room.height - 5 })
                    .gesture(PanGesture()
                      .onActionStart(() => this.onResizeStart(room.id, "room", "se", room.x, room.y, room.width, room.height))
                      .onActionUpdate((event: GestureEvent) => this.onResizeMoveRoom(room.id, event.offsetX, event.offsetY))
                      .onActionEnd(() => this.onResizeEnd()))
                }
              }
              .width(room.width)
              .height(room.height)
              .position({ x: room.x, y: room.y })
              .onClick(() => this.onTapRoom(room.id))
            }, (room: Room) => `${room.id}|${room.name}|${room.x}|${room.y}|${room.width}|${room.height}`)

            // 家具物件（上层）
            if (this.itemList.length === 0 && this.roomList.length === 0) {
              Text("从上方物件面板选择物件，或新建房间摆放到画布中")
                .fontSize(14)
                .fontColor("#999999")
            }
            ForEach(this.itemList, (item: Item) => {
              Stack() {
                Stack() {
                  if (getItemMeta(item.type).shape === "ellipse") {
                    Ellipse()
                      .width(item.width)
                      .height(item.height)
                      .fill(getItemMeta(item.type).fillColor)
                      .strokeWidth(this.selectedId === item.id && this.selectedKind === "item" ? 3 : 1.5)
                      .stroke(this.itemStroke(item))
                      .scale({ x: item.flipX ? -1 : 1, y: 1 })
                  } else if (getItemMeta(item.type).shape === "round") {
                    Rect()
                      .width(item.width)
                      .height(item.height)
                      .radius(10)
                      .fill(getItemMeta(item.type).fillColor)
                      .strokeWidth(this.selectedId === item.id && this.selectedKind === "item" ? 3 : 1.5)
                      .stroke(this.itemStroke(item))
                      .scale({ x: item.flipX ? -1 : 1, y: 1 })
                  } else {
                    Rect()
                      .width(item.width)
                      .height(item.height)
                      .fill(getItemMeta(item.type).fillColor)
                      .strokeWidth(this.selectedId === item.id && this.selectedKind === "item" ? 3 : 1.5)
                      .stroke(this.itemStroke(item))
                      .scale({ x: item.flipX ? -1 : 1, y: 1 })
                  }
                  Text(item.locked ? `🔒 ${getItemMeta(item.type).label}` : getItemMeta(item.type).label)
                    .fontSize(11)
                    .fontColor("#333333")
                    .maxLines(1)
                    .textAlign(TextAlign.Center)
                }
                .width(item.width)
                .height(item.height)
                .rotate({ angle: item.rotate, centerX: item.width / 2, centerY: item.height / 2 })
                .gesture(PanGesture()
                  .onActionStart(() => this.onPanStart(item.id, item.x, item.y))
                  .onActionUpdate((event: GestureEvent) => this.onPanMoveTo(item.id, event.offsetX, event.offsetY))
                  .onActionEnd(() => this.onPanEnd()))
                .gesture(PinchGesture()
                  .onActionUpdate((event: GestureEvent) => this.onPinch(item.id, event.scale)))
                .gesture(RotationGesture()
                  .onActionUpdate((event: GestureEvent) => this.onRotate(item.id, event.angle)))

                // 选中物件时显示四角缩放手柄（手柄不随物件旋转；锁定物件不显示手柄）
                if (this.selectedId === item.id && this.selectedKind === "item" && !item.locked) {
                  Rect()
                    .size({ width: 10, height: 10 })
                    .fill("#FFFFFF").stroke("#0077FF").strokeWidth(1.5)
                    .position({ x: -5, y: -5 })
                    .gesture(PanGesture()
                      .onActionStart(() => this.onResizeStart(item.id, "item", "nw", item.x, item.y, item.width, item.height))
                      .onActionUpdate((event: GestureEvent) => this.onResizeMoveItem(item.id, event.offsetX, event.offsetY))
                      .onActionEnd(() => this.onResizeEnd()))
                  Rect()
                    .size({ width: 10, height: 10 })
                    .fill("#FFFFFF").stroke("#0077FF").strokeWidth(1.5)
                    .position({ x: item.width - 5, y: -5 })
                    .gesture(PanGesture()
                      .onActionStart(() => this.onResizeStart(item.id, "item", "ne", item.x, item.y, item.width, item.height))
                      .onActionUpdate((event: GestureEvent) => this.onResizeMoveItem(item.id, event.offsetX, event.offsetY))
                      .onActionEnd(() => this.onResizeEnd()))
                  Rect()
                    .size({ width: 10, height: 10 })
                    .fill("#FFFFFF").stroke("#0077FF").strokeWidth(1.5)
                    .position({ x: -5, y: item.height - 5 })
                    .gesture(PanGesture()
                      .onActionStart(() => this.onResizeStart(item.id, "item", "sw", item.x, item.y, item.width, item.height))
                      .onActionUpdate((event: GestureEvent) => this.onResizeMoveItem(item.id, event.offsetX, event.offsetY))
                      .onActionEnd(() => this.onResizeEnd()))
                  Rect()
                    .size({ width: 10, height: 10 })
                    .fill("#FFFFFF").stroke("#0077FF").strokeWidth(1.5)
                    .position({ x: item.width - 5, y: item.height - 5 })
                    .gesture(PanGesture()
                      .onActionStart(() => this.onResizeStart(item.id, "item", "se", item.x, item.y, item.width, item.height))
                      .onActionUpdate((event: GestureEvent) => this.onResizeMoveItem(item.id, event.offsetX, event.offsetY))
                      .onActionEnd(() => this.onResizeEnd()))
                }
              }
              .width(item.width)
              .height(item.height)
              .position({ x: item.x, y: item.y })
              .onClick(() => this.onTapItem(item.id))
            }, (item: Item) => `${item.id}|${item.type}|${item.x}|${item.y}|${item.width}|${item.height}|${item.rotate}|${item.flipX}|${item.locked}`)
          }
          .width(CANVAS_W)
          .height(CANVAS_H)
          .clip(true)
          .border({ width: 1, color: "#D5DCE6" })
          .borderRadius(12)
          .layoutWeight(1)
          .align(Alignment.Top)
        }
      }
      .width("100%")
      .height("100%")
      .padding(12)
      .backgroundColor("#F4F7FC")

      // 房间命名弹窗
      if (this.showRoomDialog) {
        Column() {
          Column() {
            Text(this.editingRoomId === null ? "新建房间" : "重命名房间")
              .fontSize(17)
              .fontWeight(FontWeight.Medium)
              .margin({ bottom: 12 })
            TextInput({ text: this.roomDraft, placeholder: "请输入房间名称" })
              .onChange((v: string) => {
                this.roomDraft = v;
                this.roomNameError = "";
              })
            if (this.roomNameError.length > 0) {
              Text(this.roomNameError)
                .fontSize(12)
                .fontColor("#FF3B30")
                .alignSelf(ItemAlign.Start)
                .margin({ top: 6 })
            }
            Row() {
              Button("确认")
                .size({ width: 110, height: 38 })
                .borderRadius(10)
                .backgroundColor('#2F6BFF')
                .fontColor('#FFFFFF')
                .margin({ right: 12 })
                .onClick(() => this.confirmRoomDialog())
              Button("取消")
                .size({ width: 110, height: 38 })
                .borderRadius(10)
                .backgroundColor("#FFFFFF")
                .fontColor("#333333")
                .border({ width: 1, color: '#E5EAF2' })
                .onClick(() => {
                  this.showRoomDialog = false;
                  this.roomDraft = "";
                  this.roomNameError = "";
                })
            }
            .margin({ top: 14 })
          }
          .width("78%")
          .padding(16)
          .backgroundColor("#FFFFFF")
          .borderRadius(14)
        }
        .width("100%")
        .height("100%")
        .justifyContent(FlexAlign.Center)
        .backgroundColor("#00000066")
      }
    }
    .width("100%")
    .height("100%")
  }
}
