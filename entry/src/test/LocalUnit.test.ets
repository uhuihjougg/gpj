import { describe, it, expect } from '@ohos/hypium';

export default function localUnitTest() {
  describe('基础样例测试', () => {
    it('字符串包含与相等断言', 0, () => {
      const a = 'space-maker';
      const b = 'maker';
      expect(a).assertContain(b);
      expect(a).assertEqual(a);
    });
  });
}
