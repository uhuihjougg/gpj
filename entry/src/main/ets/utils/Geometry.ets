import type { Item } from "../model/SpaceModel";
import { MIN_SIZE } from "../model/SpaceModel";

/** 生成全局唯一 id（时间戳 + 随机串） */
export function genId(): string {
  return Date.now().toString(36) + Math.random().toString(36).slice(2, 8);
}

/** 数值夹取到 [min, max] */
export function clamp(value: number, min: number, max: number): number {
  if (value < min) {
    return min;
  }
  if (value > max) {
    return max;
  }
  return value;
}

/** 角度归一化到 [0, 360) */
export function normalizeAngle(deg: number): number {
  let d = deg % 360;
  if (d < 0) {
    d += 360;
  }
  return d;
}

/** 深拷贝物件列表（持久化快照 / 撤销重做使用） */
export function deepCopyItems(list: Item[]): Item[] {
  return JSON.parse(JSON.stringify(list)) as Item[];
}

/**
 * 判断物件是否越出画布边界。
 * 以物件当前轴对齐包围盒（x, y, width, height）为准。
 */
export function isOutOfBounds(item: Item, canvasW: number, canvasH: number): boolean {
  return item.x < 0 || item.y < 0
    || item.x + item.width > canvasW
    || item.y + item.height > canvasH;
}

/**
 * 判断两个物件是否轴对齐重叠。
 * 同一物件不视为重叠；分离（边贴边不算重叠）返回 false。
 */
export function isOverlap(a: Item, b: Item): boolean {
  if (a.id === b.id) {
    return false;
  }
  const separateX = a.x + a.width <= b.x || b.x + b.width <= a.x;
  const separateY = a.y + a.height <= b.y || b.y + b.height <= a.y;
  return !(separateX || separateY);
}

/** 遍历列表，返回所有互相重叠的物件 id 对（无重复对） */
export function listOverlapPairs(items: Item[]): Array<[string, string]> {
  const pairs: Array<[string, string]> = [];
  for (let i = 0; i < items.length; i++) {
    for (let j = i + 1; j < items.length; j++) {
      if (isOverlap(items[i], items[j])) {
        pairs.push([items[i].id, items[j].id]);
      }
    }
  }
  return pairs;
}

/**
 * 将物件位置钳制回画布内（保持宽高与旋转不变）。
 * 用于“一键回界”，返回新的物件对象。
 */
export function clampItemToCanvas(item: Item, canvasW: number, canvasH: number): Item {
  const width = clamp(item.width, MIN_SIZE, canvasW);
  const height = clamp(item.height, MIN_SIZE, canvasH);
  const x = clamp(item.x, 0, Math.max(0, canvasW - width));
  const y = clamp(item.y, 0, Math.max(0, canvasH - height));
  return {
    id: item.id,
    type: item.type,
    x: x,
    y: y,
    width: width,
    height: height,
    rotate: item.rotate,
    locked: item.locked,
    flipX: item.flipX
  };
}

/**
 * 按比例缩放物件，宽高同比变化，且不小于 MIN_SIZE、不大于画布尺寸。
 * 返回新的物件对象。
 */
export function scaledItem(item: Item, factor: number, canvasW: number, canvasH: number): Item {
  const width = clamp(item.width * factor, MIN_SIZE, canvasW);
  const height = clamp(item.height * factor, MIN_SIZE, canvasH);
  const x = clamp(item.x, 0, Math.max(0, canvasW - width));
  const y = clamp(item.y, 0, Math.max(0, canvasH - height));
  return {
    id: item.id,
    type: item.type,
    x: x,
    y: y,
    width: width,
    height: height,
    rotate: item.rotate,
    locked: item.locked,
    flipX: item.flipX
  };
}
