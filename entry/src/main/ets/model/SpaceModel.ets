/**
 * 空间造物局 —— 核心数据模型与元数据定义
 *
 * 说明：
 * - 画布采用固定逻辑坐标系（CANVAS_W × CANVAS_H），页面显示时再做自适应缩放；
 * - 所有物件位置、尺寸均基于该逻辑坐标系，便于持久化与冲突判定。
 */

/** 空间底图类型：宿舍 / 社团展位（至少 2 种，可继续扩展） */
export type BgType = "dorm" | "booth";

/** 可用物件类型：桌子 / 椅子 / 柜子 / 展架 / 绿植 / 标识牌 / 上床下桌 / 洗手台（至少 6 种） */
export type ItemType = "table" | "chair" | "cabinet" | "stand" | "plant" | "sign" | "bed" | "sink";

/** 单个布置物件 */
export interface Item {
  /** 全局唯一标识 */
  id: string;
  /** 物件类别 */
  type: ItemType;
  /** 左上角 x（逻辑坐标） */
  x: number;
  /** 左上角 y（逻辑坐标） */
  y: number;
  /** 逻辑宽度 */
  width: number;
  /** 逻辑高度 */
  height: number;
  /** 旋转角度（度），逆时针为正，归一化到 [0, 360) */
  rotate: number;
  /** 是否锁定：锁定后禁止拖动、缩放、旋转与删除 */
  locked: boolean;
  /** 是否水平翻转（左右镜像） */
  flipX: boolean;
}

/** 一个可命名的房间区域：四周以墙体描边表示，内部摆放家具 */
export interface Room {
  /** 全局唯一标识 */
  id: string;
  /** 房间名称（如：卧室 / 卫生间） */
  name: string;
  /** 左上角 x（逻辑坐标） */
  x: number;
  /** 左上角 y（逻辑坐标） */
  y: number;
  /** 区域逻辑宽度 */
  width: number;
  /** 区域逻辑高度 */
  height: number;
}

/** 一份可保存的空间布置方案 */
export interface LayoutScheme {
  id: string;
  name: string;
  bgType: BgType;
  itemList: Item[];
  /** 方案内的房间区域列表 */
  rooms: Room[];
  createTime: string;
  updateTime: string;
}

/** 路由参数：携带待编辑方案 id */
export interface SchemeParams {
  schemeId: string;
}

/** 单个物件的冲突状态反馈 */
export interface ItemStatus {
  /** 是否越出画布边界 */
  outOfBounds: boolean;
  /** 是否与其他物件重叠 */
  overlap: boolean;
}

/** 冲突报告：越界物件 + 重叠物件对 */
export interface ConflictReport {
  outOfBoundsIds: string[];
  overlapPairs: Array<[string, string]>;
  hasConflict: boolean;
}

/** 物件元数据：默认尺寸、配色、图形形态与展示名 */
export interface ItemMeta {
  type: ItemType;
  label: string;
  defaultWidth: number;
  defaultHeight: number;
  fillColor: string;
  strokeColor: string;
  shape: "rect" | "round" | "ellipse";
}

/** 底图元数据：展示名、底色与描述 */
export interface BgMeta {
  type: BgType;
  label: string;
  fillColor: string;
  description: string;
}

/** 物件类别 → 元数据的显式映射（ArkTS 不接受 Record 字面量，故声明为接口） */
export interface ItemMetaMap {
  table: ItemMeta;
  chair: ItemMeta;
  cabinet: ItemMeta;
  stand: ItemMeta;
  plant: ItemMeta;
  sign: ItemMeta;
  bed: ItemMeta;
  sink: ItemMeta;
}

/** 底图类型 → 元数据的显式映射 */
export interface BgMetaMap {
  dorm: BgMeta;
  booth: BgMeta;
}

/** 逻辑画布尺寸 */
export const CANVAS_W: number = 360;
export const CANVAS_H: number = 520;

/** 物件允许的最小宽 / 高（逻辑单位），防止缩放到不可见 */
export const MIN_SIZE: number = 30;

/** 新增物件的默认落点（逻辑坐标） */
export const DEFAULT_X: number = 70;
export const DEFAULT_Y: number = 70;

/** 新增房间区域的默认尺寸（逻辑坐标） */
export const ROOM_W: number = 180;
export const ROOM_H: number = 150;
/** 房间默认名称 */
export const DEFAULT_ROOM_NAME: string = "新房间";
/** 房间墙体描边宽度（逻辑单位） */
export const ROOM_WALL: number = 3;

/** 六种可用物件的元数据 */
export const ITEM_METAS: ItemMetaMap = {
  table: {
    type: "table",
    label: "桌子",
    defaultWidth: 96,
    defaultHeight: 60,
    fillColor: "#C9A67B",
    strokeColor: "#7A5A36",
    shape: "rect"
  },
  chair: {
    type: "chair",
    label: "椅子",
    defaultWidth: 48,
    defaultHeight: 48,
    fillColor: "#8FB8DE",
    strokeColor: "#3F6E96",
    shape: "round"
  },
  cabinet: {
    type: "cabinet",
    label: "柜子",
    defaultWidth: 64,
    defaultHeight: 96,
    fillColor: "#B7A6D6",
    strokeColor: "#6B5596",
    shape: "rect"
  },
  stand: {
    type: "stand",
    label: "展架",
    defaultWidth: 52,
    defaultHeight: 88,
    fillColor: "#E8B4B8",
    strokeColor: "#9E5A60",
    shape: "rect"
  },
  plant: {
    type: "plant",
    label: "绿植",
    defaultWidth: 44,
    defaultHeight: 44,
    fillColor: "#9CCB86",
    strokeColor: "#4F8A3A",
    shape: "ellipse"
  },
  sign: {
    type: "sign",
    label: "标识牌",
    defaultWidth: 72,
    defaultHeight: 34,
    fillColor: "#F2D388",
    strokeColor: "#A9822B",
    shape: "round"
  },
  bed: {
    type: "bed",
    label: "上床下桌",
    defaultWidth: 110,
    defaultHeight: 170,
    fillColor: "#D9B98C",
    strokeColor: "#8A6A3E",
    shape: "rect"
  },
  sink: {
    type: "sink",
    label: "洗手台",
    defaultWidth: 70,
    defaultHeight: 50,
    fillColor: "#F2F5F7",
    strokeColor: "#9AA7B0",
    shape: "round"
  }
};

/** 物件类别列表（供面板遍历渲染） */
export const ITEM_TYPES: ItemType[] = ["table", "chair", "cabinet", "stand", "plant", "sign", "bed", "sink"];

/** 两种空间底图的元数据 */
export const BG_METAS: BgMetaMap = {
  dorm: {
    type: "dorm",
    label: "宿舍",
    fillColor: "#EAF3FC",
    description: "单人宿舍布局，适合摆放桌椅与收纳柜"
  },
  booth: {
    type: "booth",
    label: "社团展位",
    fillColor: "#FFF3E2",
    description: "小型展位布局，适合展架、标识牌与接待桌椅"
  }
};

/** 底图类型列表 */
export const BG_TYPES: BgType[] = ["dorm", "booth"];

/** 按类别取物件元数据（用点号访问映射字段，避免索引访问接口字段） */
export function getItemMeta(type: ItemType): ItemMeta {
  switch (type) {
    case "table":
      return ITEM_METAS.table;
    case "chair":
      return ITEM_METAS.chair;
    case "cabinet":
      return ITEM_METAS.cabinet;
    case "stand":
      return ITEM_METAS.stand;
    case "plant":
      return ITEM_METAS.plant;
    case "sign":
      return ITEM_METAS.sign;
    case "bed":
      return ITEM_METAS.bed;
    case "sink":
      return ITEM_METAS.sink;
    default:
      return ITEM_METAS.table;
  }
}

/** 按底图类型取元数据 */
export function getBgMeta(type: BgType): BgMeta {
  if (type === "dorm") {
    return BG_METAS.dorm;
  }
  return BG_METAS.booth;
}
