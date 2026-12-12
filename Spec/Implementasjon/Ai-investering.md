# AI-investering (#188)

Etter oppstart (`AiWorkplace.guard_startup`) og matbuffer følger AI-en et sticky mål
(`Player.ai_investment_goal`: arbeidsplass-id eller `longhouse`).

- Netto månedlig verdi og 12-måneders bygg-score: `AiInvestment` (tall fra
  `SettlementEconomy` / `Workplace` / `ResourceConstants`).
- Materialer til målet er reservert; andre bygg bruker `spendable`.
- `AiDecisionEngine`: pursue → bolig → (skip materialer bare uten mål) → idle → marked.
- Persistens: `ai_investment_goal` i `settlements_save_section`.

Markedsswap deaktiverer ikke sticky-målet og bygger ikke med reserverte materialer
(`AiWorkplace.staff` / `_adjust_slots_for_market_value`). Kapasitetsbytte dropper ikke
åker mens matbufferen er lav.

Test: `test_ai_investment.gd` (inkl. 12 startmåneder via full `AiDecisionEngine`).
