import { legacyHapTasks } from '@ohos/hvigor-ohos-plugin';

import { existsSync, writeFileSync } from 'fs';
import { join } from 'path';

// Private snapshots never enter source control. A clean checkout uses sample data.
const local = join(__dirname, 'src/main/js/MainAbility/common/local.js');
if (!existsSync(local)) {
  writeFileSync(local, 'export default null;\n');
}

export default {
  system: legacyHapTasks, /* Built-in plugin of Hvigor. It cannot be modified. */
  plugins: []             /* Custom plugin to extend the functionality of Hvigor. */
}