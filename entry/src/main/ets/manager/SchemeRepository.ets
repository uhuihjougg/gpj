import preferences from '@ohos.data.preferences';
import common from '@ohos.app.ability.common';
import type { LayoutScheme } from '../model/SpaceModel';
import {
  buildConflictReport,
  deserializeSchemes,
  isValidSchemeShape,
  parseImportSchemes,
  serializeSchemes,
  validateRoomName,
  validateSchemeName
} from '../utils/ModelRules';

// 纯业务规则从 ModelRules 复用并向外再导出，页面层统一从仓储模块引入
export { buildConflictReport, deserializeSchemes, isValidSchemeShape, parseImportSchemes, serializeSchemes, validateRoomName, validateSchemeName };

const PREF_NAME: string = "space_maker_data";
const KEY_LIST: string = "scheme_list";

let pref: preferences.Preferences | null = null;

/** 初始化 Preferences 持久化存储，需在 Ability / 页面加载早期调用 */
export async function initRepository(ctx: common.UIAbilityContext): Promise<void> {
  pref = await preferences.getPreferences(ctx, PREF_NAME);
}

/** 从持久化存储读取全部方案；存储损坏时返回空列表 */
export async function loadSchemes(): Promise<LayoutScheme[]> {
  if (!pref) {
    return [];
  }
  const text: string = pref.getSync(KEY_LIST, "[]") as string;
  return deserializeSchemes(text);
}

/** 把全部方案写入持久化存储并落盘 */
export async function saveSchemes(list: LayoutScheme[]): Promise<void> {
  if (!pref) {
    return;
  }
  await pref.putSync(KEY_LIST, serializeSchemes(list));
  await pref.flush();
}
