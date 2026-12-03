// Preload (node -r): remove the cBioPortal configurations from validate/goldstandard.js's exported CONFIGS array
// in place, so every script that reuses them runs on the datasets that can be rebuilt without the cBioPortal API.
'use strict';
const GS = require(process.env.P63_GS);
for (let i = GS.CONFIGS.length - 1; i >= 0; i--) if (GS.CONFIGS[i].ds.startsWith('cbio')) GS.CONFIGS.splice(i, 1);
