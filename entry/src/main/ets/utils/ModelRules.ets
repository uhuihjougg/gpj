import type { ConflictReport, Item, LayoutScheme, Room } from '../model/SpaceModel';
import { CANVAS_H, CANVAS_W } from '../model/SpaceModel';
import { isOutOfBounds, listOverlapPairs } from './Geometry';

/** 名称校验结果 */
export interface NameCheck {
  ok: boolean;
  reason: string;
}

/**
 * 方案名称校验：
 * - 去除首尾空格后不能为空；
 * - 长度不超过 20 个字符；
 * - 不能与现有方案重名（编辑时可排除自身）。
 */
export function validateSchemeName(name: string, existing: LayoutScheme[], excludeId?: string): NameCheck {
  const trimmed: string = name.trim();
  if (trimmed.length === 0) {
    return { ok: false, reason: "方案名称不能为空" };
  }
  if (trimmed.length > 20) {
    return { ok: false, reason: "名称不能超过 20 个字符" };
  }
  const duplicated: boolean = existing.some(s => s.name.trim() === trimmed && s.id !== excludeId);
  if (duplicated) {
    return { ok: false, reason: "已存在同名方案，请更换名称" };
  }
  return { ok: true, reason: "" };
}

/** 方案列表序列化为 JSON 字符串（持久化写入） */
export function serializeSchemes(list: LayoutScheme[]): string {
  return JSON.stringify(list);
}

/** JSON 字符串反序列化为方案列表；损坏数据时返回空列表而不抛异常；兼容旧版本缺 rooms 字段 */
export function deserializeSchemes(text: string): LayoutScheme[] {
  if (!text) {
    return [];
  }
  try {
    const parsed: Object = JSON.parse(text);
    if (!Array.isArray(parsed)) {
      return [];
    }
    const rawList: Object[] = parsed as Object[];
    return rawList.map((raw: Object): LayoutScheme => {
      const s = raw as LayoutScheme;
      const rawItems: Item[] = Array.isArray(s.itemList) ? s.itemList : [];
      const items: Item[] = rawItems.map((it: Item): Item => {
        const item: Item = {
          id: it.id,
          type: it.type,
          x: it.x,
          y: it.y,
          width: it.width,
          height: it.height,
          rotate: it.rotate,
          locked: it.locked === true,
          flipX: it.flipX === true
        };
        return item;
      });
      const rooms: Room[] = Array.isArray(s.rooms) ? s.rooms : [];
      const scheme: LayoutScheme = {
        id: s.id,
        name: s.name,
        bgType: s.bgType,
        itemList: items,
        rooms: rooms,
        createTime: s.createTime,
        updateTime: s.updateTime
      };
      return scheme;
    });
  } catch {
    return [];
  }
}

/** 方案名称校验：去首尾空格后不能为空，长度不超过 12 个字符；
 * 房间名不要求全局唯一，故不与其他方案比较。
 */
export function validateRoomName(name: string, existing: Room[], excludeId?: string): NameCheck {
  const trimmed: string = name.trim();
  if (trimmed.length === 0) {
    return { ok: false, reason: "房间名称不能为空" };
  }
  if (trimmed.length > 12) {
    return { ok: false, reason: "房间名不能超过 12 个字符" };
  }
  const duplicated: boolean = existing.some(r => r.name.trim() === trimmed && r.id !== excludeId);
  if (duplicated) {
    return { ok: false, reason: "本方案内已存在同名房间" };
  }
  return { ok: true, reason: "" };
}

/** 根据当前方案生成冲突报告（越界物件 + 重叠物件对） */
export function buildConflictReport(scheme: LayoutScheme): ConflictReport {
  const outOfBoundsIds: string[] = [];
  scheme.itemList.forEach(it => {
    if (isOutOfBounds(it, CANVAS_W, CANVAS_H)) {
      outOfBoundsIds.push(it.id);
    }
  });
  const overlapPairs = listOverlapPairs(scheme.itemList);
  return {
    outOfBoundsIds,
    overlapPairs,
    hasConflict: outOfBoundsIds.length > 0 || overlapPairs.length > 0
  };
}

/** 校验导入方案的结构是否合法：名称非空、底图合法、物件与房间为数组 */
export function isValidSchemeShape(s: LayoutScheme): boolean {
  if (s === null || s === undefined) {
    return false;
  }
  if (typeof s.name !== "string" || s.name.trim().length === 0) {
    return false;
  }
  if (s.bgType !== "dorm" && s.bgType !== "booth") {
    return false;
  }
  if (!Array.isArray(s.itemList) || !Array.isArray(s.rooms)) {
    return false;
  }
  return true;
}

/** 解析导入的 JSON 文本，兼容单个方案对象或方案数组；损坏 / 空文本返回空列表 */
export function parseImportSchemes(text: string): LayoutScheme[] {
  if (!text) {
    return [];
  }
  try {
    const parsed: Object = JSON.parse(text);
    const raw: Object[] = Array.isArray(parsed) ? parsed as Object[] : [parsed as Object];
    const schemes: LayoutScheme[] = raw.map((o: Object): LayoutScheme => o as LayoutScheme);
    return schemes.filter((s: LayoutScheme) => isValidSchemeShape(s));
  } catch {
    return [];
  }
}
