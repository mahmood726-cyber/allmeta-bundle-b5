# Worked example source (extracted 2026-10-31 by Claude, before any app run on these data)
- Article: "Survival benefit of oral systemic monotherapy in previously treated metastatic colorectal cancer: a meta-analysis".
  The Oncologist 2026; DOI 10.1093/oncolo/oyag175; PMID 42104118; PMCID PMC13264436.
- Licence verified on the article page https://pmc.ncbi.nlm.nih.gov/articles/PMC13264436/ (2026-10-31):
  "This is an Open Access article distributed under the terms of the Creative Commons Attribution License"
  (https://creativecommons.org/licenses/by/4.0/); copyright "(c) The Author(s) 2026. Published by Oxford University Press."
- Values: per-trial difference in 12-month RMST (months), 95% CI, read from Figure 4D (OS) and Figure 5D (PFS), the published
  forest plots (factual values; the figure images themselves are NOT redistributed in the archive).
  Figure 4 jpg sha256 d62345fff31aadfd8258511b00f9e41e5bf25eeecceb39206cf98e52fffb343f
  (https://cdn.ncbi.nlm.nih.gov/pmc/blobs/ee4a/13264436/1cfbc26ea227/oyag175f4.jpg);
  Figure 5 jpg sha256 af9fa438644fde7a066dd14122ce79ea104f758abdbde1ca6e581124abc899c6
  (https://cdn.ncbi.nlm.nih.gov/pmc/blobs/ee4a/13264436/173725dcd635/oyag175f5.jpg).
- Common horizon tau* = 12 months (both outcomes). Six placebo-controlled phase III trials (CONCUR, CORRECT, FRESCO, FRESCO-2,
  RECOURSE, TERRA).
- Published pooled values (figure, 2 dp): OS RE 1.25 [0.69, 1.82], FE 1.25 [0.69, 1.82], I2 0%, tau2 0;
  PFS RE 1.90 [1.41, 2.39], FE 1.88 [1.46, 2.30], I2 25.49%, tau2 0.09. The paper states REML with metafor 4.4 / R 4.4.1.
- Per-trial SE is not printed; it is derived as SE = (hi - lo) / (2 qnorm(0.975)) from the 2-dp CI (rounding: CI half-widths
  carry +/-0.005 error, so derived SEs are approximate; the app-vs-R comparison uses the identical derived inputs, so this does
  not affect the gate; reproduction of the published pooled values is reported at the published 2-dp precision only).
