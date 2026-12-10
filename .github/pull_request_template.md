## Hva og hvorfor

<!-- Kort beskrivelse. Lenk issue: "Resolves #N" eller "Part of #N". -->

## Testing

- [ ] `tools/ci/run_godot_tests.sh` er grønn lokalt (eller CI `godot-tests` er grønn)
- [ ] Ny eller endret spillogikk har enhetstester i `prototype/tests/test_*.gd` (se `AGENTS.md`). Tester i `dev_tools/` kjøres ikke, og CI avviser dem.
- [ ] Visuelle endringer er sjekket i spillet eller testscene (legg ved skjermbilde)

## Arkitektur

- [ ] `game_engine/` bruker ikke rendering, AI, UI eller dev_tools (`test_architecture` sjekker dette)
- [ ] Logikk er skilt fra visning: tilstand og regler i motoren, noder og materialer i `game_rendering/`
- [ ] Ingen utilsiktet endring av lagringsformat; eldre lagringer kan fortsatt lastes
- [ ] Statisk typing (`:=` / eksplisitte typer) og navnekonvensjoner fra `.cursor/rules/godot-4.6.mdc`
