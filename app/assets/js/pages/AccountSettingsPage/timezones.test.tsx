import { applyLanguage } from "@/i18n";
import { getTimezones } from "./timezones";

afterEach(async () => {
  await applyLanguage("en");
});

it("translates labels at call time without changing timezone IDs or ordering", async () => {
  await applyLanguage("en");
  const english = getTimezones();
  await applyLanguage("pt-BR");
  const portuguese = getTimezones();
  expect(portuguese.map(({ value }) => value)).toEqual(english.map(({ value }) => value));
  expect(portuguese.find(({ value }) => value === "America/Los_Angeles")?.label).toBe(
    "(UTC-08:00) Horário do Pacífico (EUA e Canadá)",
  );
  await applyLanguage("en");
  expect(getTimezones()).toEqual(english);
});
