import spaceMakerTest from './SpaceMaker.test';
import localUnitTest from './LocalUnit.test';

export default function testsuite() {
  localUnitTest();
  spaceMakerTest();
}
