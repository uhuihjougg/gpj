import type { Item } from "../model/SpaceModel";
import { deepCopyItems } from "../utils/Geometry";

/** 单份方案最多保留的历史快照条数 */
const MAX_HISTORY: number = 30;

/**
 * 撤销 / 重做管理器。
 * 按方案 id 隔离历史栈，避免多份方案之间操作记录串扰；
 * 每次会改变状态的操作前先 save 快照，新操作会清空重做栈。
 */
export class HistoryManager {
  /** 方案 id → 快照栈（每个快照是一份 Item[]） */
  private undoStack: Map<string, Item[][]> = new Map();
  private redoStack: Map<string, Item[][]> = new Map();

  /** 取到某方案的快照栈，不存在则建空栈 */
  private ensure(map: Map<string, Item[][]>, key: string): Item[][] {
    let arr = map.get(key);
    if (!arr) {
      arr = [];
      map.set(key, arr);
    }
    return arr;
  }

  /** 操作前保存当前快照，并清空对应重做栈 */
  save(schemeId: string, current: Item[]): void {
    const undo = this.ensure(this.undoStack, schemeId);
    undo.push(deepCopyItems(current));
    if (undo.length > MAX_HISTORY) {
      undo.shift();
    }
    this.redoStack.set(schemeId, []);
  }

  canUndo(schemeId: string): boolean {
    const undo = this.undoStack.get(schemeId) ?? [];
    return undo.length > 0;
  }

  canRedo(schemeId: string): boolean {
    const redo = this.redoStack.get(schemeId) ?? [];
    return redo.length > 0;
  }

  /** 撤销：返回上一份快照；无可撤销时返回 null */
  undo(schemeId: string, current: Item[]): Item[] | null {
    const undo = this.undoStack.get(schemeId) ?? [];
    if (undo.length === 0) {
      return null;
    }
    const redo = this.ensure(this.redoStack, schemeId);
    redo.push(deepCopyItems(current));
    return undo.pop() as Item[];
  }

  /** 重做：返回下一份快照；无可重做时返回 null */
  redo(schemeId: string, current: Item[]): Item[] | null {
    const redo = this.redoStack.get(schemeId) ?? [];
    if (redo.length === 0) {
      return null;
    }
    const undo = this.ensure(this.undoStack, schemeId);
    undo.push(deepCopyItems(current));
    return redo.pop() as Item[];
  }

  /** 清空指定方案的历史记录 */
  reset(schemeId: string): void {
    this.undoStack.set(schemeId, []);
    this.redoStack.set(schemeId, []);
  }

  /** 清空全部历史记录 */
  clearAll(): void {
    this.undoStack.clear();
    this.redoStack.clear();
  }
}

/** 全局单例 */
export const historyManager = new HistoryManager();
