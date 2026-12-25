import { describe, it, expect } from '@ohos/hypium';
import type { Item, ItemType, LayoutScheme, Room } from '../main/ets/model/SpaceModel';
import { CANVAS_H, CANVAS_W, MIN_SIZE } from '../main/ets/model/SpaceModel';
import {
  clampItemToCanvas,
  isOutOfBounds,
  isOverlap,
  normalizeAngle,
  scaledItem
} from '../main/ets/utils/Geometry';
import { HistoryManager } from '../main/ets/manager/HistoryManager';
import {
  buildConflictReport,
  deserializeSchemes,
  parseImportSchemes,
  serializeSchemes,
  validateRoomName,
  validateSchemeName
} from '../main/ets/utils/ModelRules';

/** 构造测试物件的辅助函数 */
function makeItem(id: string, x: number, y: number, w: number, h: number,
  rotate: number = 0, locked: boolean = false, flipX: boolean = false): Item {
  return { id, type: "table" as ItemType, x, y, width: w, height: h, rotate, locked, flipX };
}

export default function spaceMakerTest() {
  describe('空间造物局 业务单元测试', () => {

    // 1. 正常：完全位于画布内的物件不判越界
    it('界内物件不判越界', 0, () => {
      const item = makeItem("in", 20, 20, 50, 50);
      expect(isOutOfBounds(item, CANVAS_W, CANVAS_H)).assertFalse();
    });

    // 2. 边界：左侧 / 上侧越界应判越界
    it('左侧上侧越界判越界', 0, () => {
      const left = makeItem("left", -5, 20, 50, 50);
      const top = makeItem("top", 20, -8, 50, 50);
      expect(isOutOfBounds(left, CANVAS_W, CANVAS_H)).assertTrue();
      expect(isOutOfBounds(top, CANVAS_W, CANVAS_H)).assertTrue();
    });

    // 3. 边界：右侧 / 下侧越界应判越界
    it('右侧下侧越界判越界', 0, () => {
      const right = makeItem("right", CANVAS_W - 20, 20, 50, 50);
      const bottom = makeItem("bottom", 20, CANVAS_H - 20, 50, 50);
      expect(isOutOfBounds(right, CANVAS_W, CANVAS_H)).assertTrue();
      expect(isOutOfBounds(bottom, CANVAS_W, CANVAS_H)).assertTrue();
    });

    // 4. 边界：缩放后尺寸不小于最小限制，也不超出画布
    it('缩放受最小尺寸与画布边界约束', 0, () => {
      const item = makeItem("s", 30, 30, 60, 60);
      const shrunk = scaledItem(item, 0.1, CANVAS_W, CANVAS_H);
      expect(shrunk.width >= MIN_SIZE).assertTrue();
      expect(shrunk.height >= MIN_SIZE).assertTrue();
      const enlarged = scaledItem(item, 10, CANVAS_W, CANVAS_H);
      expect(enlarged.width <= CANVAS_W).assertTrue();
      expect(enlarged.height <= CANVAS_H).assertTrue();
    });

    // 5. 重叠：贴边不算重叠，相交判重叠，同一物件不判重叠
    it('重叠判定：贴边分离、相交重叠、自身不重叠', 0, () => {
      const a = makeItem("a", 0, 0, 40, 40);
      const touching = makeItem("b", 40, 0, 40, 40);
      const overlap = makeItem("c", 20, 20, 40, 40);
      expect(isOverlap(a, touching)).assertFalse();
      expect(isOverlap(a, overlap)).assertTrue();
      expect(isOverlap(a, a)).assertFalse();
    });

    // 6. 正常：撤销回到上一快照，重做恢复
    it('撤销重做可往返恢复状态', 0, () => {
      const hm = new HistoryManager();
      const before = [makeItem("a", 0, 0, 40, 40)];
      const after = [makeItem("a", 0, 0, 40, 40), makeItem("b", 10, 10, 40, 40)];
      hm.save("p1", before);
      hm.save("p1", after);
      const undone = hm.undo("p1", after);
      expect(undone !== null).assertTrue();
      const undoneList: Item[] = undone ?? [];
      expect(undoneList.length).assertEqual(1);
      const redone = hm.redo("p1", undoneList);
      expect(redone !== null).assertTrue();
      const redoneList: Item[] = redone ?? [];
      expect(redoneList.length).assertEqual(2);
    });

    // 7. 异常 / 边界：空栈撤销重做返回 null，不同方案历史隔离
    it('空栈撤销重做返回 null 且方案间历史隔离', 0, () => {
      const hm = new HistoryManager();
      const current = [makeItem("a", 0, 0, 40, 40)];
      expect(hm.undo("p1", current)).assertNull();
      expect(hm.redo("p1", current)).assertNull();
      hm.save("p1", current);
      expect(hm.canUndo("p1")).assertTrue();
      expect(hm.canUndo("p2")).assertFalse();
    });

    // 8. 名称校验：空名、纯空格、重名、超长失败，合法名通过
    it('方案名称校验规则', 0, () => {
      const existing: LayoutScheme[] = [
        { id: "e1", name: "宿舍A", bgType: "dorm", itemList: [], rooms: [], createTime: "t", updateTime: "t" }
      ];
      expect(validateSchemeName("", existing).ok).assertFalse();
      expect(validateSchemeName("   ", existing).ok).assertFalse();
      expect(validateSchemeName("宿舍A", existing).ok).assertFalse();
      expect(validateSchemeName("宿舍A", existing, "e1").ok).assertTrue();
      expect(validateSchemeName("这是一个超过二十个字符的方案名称用来测试长度限制", existing).ok).assertFalse();
      expect(validateSchemeName("社团展位", existing).ok).assertTrue();
    });

    // 9. 数据：序列化往返一致；损坏文本反序列化为空列表
    it('方案序列化往返一致且损坏数据不崩溃', 0, () => {
      const scheme: LayoutScheme = {
        id: "s1", name: "测试方案", bgType: "booth",
        itemList: [makeItem("a", 1, 1, 40, 40)],
        rooms: [{ id: "r1", name: "卧室", x: 20, y: 20, width: 160, height: 120 }],
        createTime: "t1", updateTime: "t2"
      };
      const text = serializeSchemes([scheme]);
      const back = deserializeSchemes(text);
      expect(back.length).assertEqual(1);
      expect(back[0].name).assertEqual("测试方案");
      expect(back[0].itemList.length).assertEqual(1);
      expect(back[0].rooms.length).assertEqual(1);
      expect(back[0].rooms[0].name).assertEqual("卧室");
      expect(deserializeSchemes("{broken json").length).assertEqual(0);
      expect(deserializeSchemes("").length).assertEqual(0);
    });

    // 10. 冲突报告：识别越界物件与重叠物件对
    it('冲突报告标记越界与重叠', 0, () => {
      const scheme: LayoutScheme = {
        id: "s", name: "冲突样例", bgType: "dorm",
        itemList: [
          makeItem("out", CANVAS_W - 10, CANVAS_H - 10, 40, 40),
          makeItem("o1", 20, 20, 60, 60),
          makeItem("o2", 40, 40, 60, 60)
        ],
        rooms: [],
        createTime: "t", updateTime: "t"
      };
      const report = buildConflictReport(scheme);
      expect(report.hasConflict).assertTrue();
      expect(report.outOfBoundsIds.includes("out")).assertTrue();
      expect(report.overlapPairs.length).assertEqual(1);
    });

    // 附加：角度归一化到 [0, 360)
    it('旋转角度归一化到 0~360 度', 0, () => {
      expect(normalizeAngle(380)).assertEqual(20);
      expect(normalizeAngle(-30)).assertEqual(330);
      expect(normalizeAngle(45)).assertEqual(45);
    });

    // 附加：回界钳制把越界物件拉回画布内
    it('回界钳制后物件位于画布内', 0, () => {
      const out = makeItem("o", CANVAS_W + 20, CANVAS_H + 20, 50, 50);
      const fixed = clampItemToCanvas(out, CANVAS_W, CANVAS_H);
      expect(isOutOfBounds(fixed, CANVAS_W, CANVAS_H)).assertFalse();
    });

    // 11. 房间名称校验：空名、纯空格、同名失败，合法名通过
    it('房间名称校验规则', 0, () => {
      const existing: Room[] = [{ id: "r1", name: "卧室", x: 0, y: 0, width: 100, height: 100 }];
      expect(validateRoomName("", existing).ok).assertFalse();
      expect(validateRoomName("   ", existing).ok).assertFalse();
      expect(validateRoomName("卧室", existing).ok).assertFalse();
      expect(validateRoomName("卧室", existing, "r1").ok).assertTrue();
      expect(validateRoomName("卫生间", existing).ok).assertTrue();
      expect(validateRoomName("这是一个超过十二个字符的房间名用来测试", existing).ok).assertFalse();
    });

    // 12. 兼容：旧版本方案缺 rooms 字段时反序列化为空房间列表
    it('旧数据缺 rooms 字段反序列化为空房间', 0, () => {
      const legacy = '[{"id":"l1","name":"旧方案","bgType":"dorm","itemList":[],"createTime":"t","updateTime":"t"}]';
      const back = deserializeSchemes(legacy);
      expect(back.length).assertEqual(1);
      expect(Array.isArray(back[0].rooms)).assertTrue();
      expect(back[0].rooms.length).assertEqual(0);
    });

    // 13. 导入解析：方案数组与单个方案对象均可解析，合法方案保留
    it('导入解析兼容数组与单个方案对象', 0, () => {
      const arr = '[{"id":"a","name":"方案A","bgType":"dorm","itemList":[],"rooms":[],"createTime":"t","updateTime":"t"}]';
      const one = '{"id":"b","name":"方案B","bgType":"booth","itemList":[],"rooms":[],"createTime":"t","updateTime":"t"}';
      expect(parseImportSchemes(arr).length).assertEqual(1);
      expect(parseImportSchemes(one).length).assertEqual(1);
    });

    // 14. 导入解析：损坏文本与结构非法的方案被过滤，不崩溃
    it('导入解析过滤损坏与结构非法方案', 0, () => {
      expect(parseImportSchemes("{broken").length).assertEqual(0);
      expect(parseImportSchemes("").length).assertEqual(0);
      const bad = '[{"id":"x","name":"","bgType":"dorm","itemList":[],"rooms":[]},{"id":"y","name":"坏底图","bgType":"xxx","itemList":[]}]';
      expect(parseImportSchemes(bad).length).assertEqual(0);
    });

    // 15. 锁定：旧数据物件缺 locked 字段兜底为未锁定；锁定状态序列化往返保留
    it('锁定状态旧数据兜底且序列化往返保留', 0, () => {
      const legacy = '[{"id":"s1","name":"旧方案","bgType":"dorm",'
        + '"itemList":[{"id":"i1","type":"table","x":1,"y":1,"width":40,"height":40,"rotate":0}],'
        + '"rooms":[],"createTime":"t","updateTime":"t"}]';
      const back = deserializeSchemes(legacy);
      expect(back.length).assertEqual(1);
      expect(back[0].itemList[0].locked).assertFalse();

      const lockedScheme: LayoutScheme = {
        id: "s2", name: "锁定方案", bgType: "dorm",
        itemList: [makeItem("i2", 1, 1, 40, 40, 0, true)],
        rooms: [], createTime: "t", updateTime: "t"
      };
      const text = serializeSchemes([lockedScheme]);
      const back2 = deserializeSchemes(text);
      expect(back2.length).assertEqual(1);
      expect(back2[0].itemList[0].locked).assertTrue();
    });

    // 16. 翻转：旧数据物件缺 flipX 字段兜底为未翻转；翻转状态序列化往返保留
    it('翻转状态旧数据兜底且序列化往返保留', 0, () => {
      const legacy = '[{"id":"s1","name":"旧方案","bgType":"dorm",'
        + '"itemList":[{"id":"i1","type":"table","x":1,"y":1,"width":40,"height":40,"rotate":0,"locked":false}],'
        + '"rooms":[],"createTime":"t","updateTime":"t"}]';
      const back = deserializeSchemes(legacy);
      expect(back.length).assertEqual(1);
      expect(back[0].itemList[0].flipX).assertFalse();

      const flipScheme: LayoutScheme = {
        id: "s2", name: "翻转方案", bgType: "dorm",
        itemList: [makeItem("i2", 1, 1, 40, 40, 0, false, true)],
        rooms: [], createTime: "t", updateTime: "t"
      };
      const text = serializeSchemes([flipScheme]);
      const back2 = deserializeSchemes(text);
      expect(back2.length).assertEqual(1);
      expect(back2[0].itemList[0].flipX).assertTrue();
    });
  });
}
