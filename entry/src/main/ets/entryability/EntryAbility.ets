import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { initRepository } from '../manager/SchemeRepository';

const DOMAIN: number = 0x0000;

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    // 应用启动早期初始化持久化存储，保证方案数据可跨进程恢复
    initRepository(this.context).then(() => {
      hilog.info(DOMAIN, 'SpaceMaker', 'preferences initialized');
    }).catch((err: Error) => {
      hilog.error(DOMAIN, 'SpaceMaker', 'init preferences failed: %{public}s', err.message);
    });
    hilog.info(DOMAIN, 'SpaceMaker', 'Ability onCreate');
  }

  onDestroy(): void {
    hilog.info(DOMAIN, 'SpaceMaker', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(DOMAIN, 'SpaceMaker', 'Ability onWindowStageCreate');
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'SpaceMaker', 'load content failed: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, 'SpaceMaker', 'load content succeeded');
    });
  }

  onWindowStageDestroy(): void {
    hilog.info(DOMAIN, 'SpaceMaker', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    hilog.info(DOMAIN, 'SpaceMaker', 'Ability onForeground');
  }

  onBackground(): void {
    hilog.info(DOMAIN, 'SpaceMaker', 'Ability onBackground');
  }
}
