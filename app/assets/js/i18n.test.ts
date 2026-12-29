import i18n, { applyLanguage, tn } from "./i18n";

describe("i18n", () => {
  it("renders work-management copy in English when English is selected", async () => {
    await applyLanguage("en");
    expect(i18n.t("Create milestone")).toBe("Create milestone");
    expect(i18n.t("Failed to update task due date")).toBe("Failed to update task due date");
    expect(i18n.t("No discussions yet")).toBe("No discussions yet");
    expect(i18n.t("Your drafts ({{count}})", { count: 3 })).toBe("Your drafts (3)");
    expect(tn("1 completed milestone", "{{count}} completed milestones", 0)).toBe("0 completed milestones");
    expect(i18n.t("Close Project")).toBe("Close Project");
    expect(i18n.t("Archive “{{name}}”?", { name: "Launch <QA>" })).toBe("Archive “Launch <QA>”?");
    expect(tn("1 day after project starts", "{{count}} days after project starts", 5)).toBe(
      "5 days after project starts",
    );
  });
  it("falls back to the English message identifier", () => {
    expect(i18n.t("Not yet translated")).toEqual("Not yet translated");
  });

  it("interpolates named placeholders", () => {
    expect(i18n.t("Hello {{name}}", { name: "Ada" })).toEqual("Hello Ada");
  });

  it("looks up context with the catalog separator", () => {
    i18n.addResourceBundle("en", "translation", { "Close|button": "Close dialog" }, true, true);

    expect(i18n.t("Close", { context: "button" })).toEqual("Close dialog");
  });

  it("selects language-aware plural forms", () => {
    i18n.addResourceBundle(
      "en",
      "translation",
      {
        "1 task_one": "1 task",
        "1 task_other": "{{count}} tasks",
      },
      true,
      true,
    );

    expect(tn("1 task", "{{count}} tasks", 1)).toEqual("1 task");
    expect(tn("1 task", "{{count}} tasks", 3)).toEqual("3 tasks");
  });

  it("keeps rich-text tags in the translated string", () => {
    const key = "Click <link>here</link> to continue";
    i18n.addResourceBundle("en", "translation", { [key]: key }, true, true);

    expect(i18n.t(key)).toEqual(key);
  });

  describe("Spanish", () => {
    afterEach(async () => {
      await applyLanguage("en");
    });

    it("uses the glossary and distinguishes labels by meaning", async () => {
      await applyLanguage("es");
      expect(i18n.t("My Account")).toBe("Mi cuenta");
      expect(i18n.t("Champion")).toBe("Responsable");
      expect(i18n.t("Reviewer")).toBe("Revisor");
      expect(i18n.t("Start")).toBe("Valor inicial");
      expect(i18n.t("Target")).toBe("Valor objetivo");
      expect(i18n.t("People", { context: "navigation" })).toBe("Personas");
      expect(i18n.t("People")).toBe("Personas");
      expect(i18n.t("Edit Access")).toBe("Edición");
      expect(i18n.t("Edit access")).toBe("Editar acceso");
      expect(i18n.t("Pending", { context: "work status" })).toBe("Sin iniciar");
      expect(i18n.t("Pending")).toBe("Pendiente");
      expect(i18n.t("Title", { context: "person" })).toBe("Cargo");
      expect(i18n.t("Title", { context: "resource" })).toBe("Título");
      expect(i18n.t("Return")).toBe("Intro");
    });

    it("handles zero, fractions, and the million plural category", async () => {
      await applyLanguage("es");
      for (const count of [0, 0.5, 1, 1.5, 2, 2.5, 1_000_000]) {
        expect(tn("1 task", "{{count}} tasks", count)).toBe(`${count} ${count === 1 ? "tarea" : "tareas"}`);
      }
    });

    it("preserves user content and falls back to English for missing messages", async () => {
      await applyLanguage("es");
      expect(i18n.t("Archive “{{name}}”?", { name: "Launch <QA>" })).toBe("¿Archivar «Launch <QA>»?");
      expect(i18n.t("Not yet translated")).toBe("Not yet translated");
      for (const count of [0, 0.5, 1, 1.5, 2, 1_000_000]) {
        expect(tn("1 missing plural", "{{count}} missing plurals", count)).toBe(
          count === 1 ? "1 missing plural" : `${count} missing plurals`,
        );
      }
    });

    it("switches back to English when selected", async () => {
      await applyLanguage("es");
      expect(i18n.t("My Account")).toBe("Mi cuenta");
      await applyLanguage("en");
      expect(i18n.t("My Account")).toBe("My Account");
    });
  });

  describe("French", () => {
    afterEach(async () => {
      await applyLanguage("en");
    });

    it("uses the glossary and distinguishes labels by meaning", async () => {
      await applyLanguage("fr");
      expect(i18n.t("My Account")).toBe("Mon compte");
      expect(i18n.t("Champion")).toBe("Responsable");
      expect(i18n.t("Reviewer")).toBe("Référent");
      expect(i18n.t("Start")).toBe("Valeur initiale");
      expect(i18n.t("Target")).toBe("Valeur cible");
      expect(i18n.t("People", { context: "navigation" })).toBe("Annuaire");
      expect(i18n.t("People")).toBe("Personnes");
      expect(i18n.t("Edit Access")).toBe("Peut modifier");
      expect(i18n.t("Edit access")).toBe("Modifier l’accès");
      expect(i18n.t("Pending", { context: "work status" })).toBe("Non commencé");
      expect(i18n.t("Pending")).toBe("En attente");
      expect(i18n.t("Title", { context: "person" })).toBe("Poste");
      expect(i18n.t("Title", { context: "resource" })).toBe("Titre");
      expect(i18n.t("Return")).toBe("Entrée");
    });

    it("handles zero, fractions, and the million plural category", async () => {
      await applyLanguage("fr");
      for (const count of [0, 0.5, 1, 1.5, 2, 2.5, 1_000_000]) {
        expect(tn("1 task", "{{count}} tasks", count)).toBe(`${count} ${count < 2 ? "tâche" : "tâches"}`);
      }
    });

    it("preserves user content and falls back to English for missing messages", async () => {
      await applyLanguage("fr");
      expect(i18n.t("Archive “{{name}}”?", { name: "Launch <QA>" })).toBe("Archiver « Launch <QA> » ?");
      expect(i18n.t("Not yet translated")).toBe("Not yet translated");
      for (const count of [0, 0.5, 1, 1.5, 2, 1_000_000]) {
        expect(tn("1 missing plural", "{{count}} missing plurals", count)).toBe(
          count === 1 ? "1 missing plural" : `${count} missing plurals`,
        );
      }
    });

    it("switches back to English when selected", async () => {
      await applyLanguage("fr");
      expect(i18n.t("My Account")).toBe("Mon compte");
      await applyLanguage("en");
      expect(i18n.t("My Account")).toBe("My Account");
    });
  });

  describe("Russian", () => {
    afterEach(async () => {
      await applyLanguage("en");
    });

    it("uses glossary terms and context-specific labels", async () => {
      await applyLanguage("ru");
      expect(i18n.t("My Account")).toBe("Моя учётная запись");
      expect(i18n.t("Champion")).toBe("Ответственный");
      expect(i18n.t("Reviewer")).toBe("Куратор");
      expect(i18n.t("Start")).toBe("Начальное значение");
      expect(i18n.t("Target")).toBe("Целевое значение");
      expect(i18n.t("Edit access")).toBe("Изменить доступ");
      expect(i18n.t("Pending", { context: "work status" })).toBe("Не начато");
      expect(i18n.t("Title", { context: "person" })).toBe("Должность");
      expect(i18n.t("Title", { context: "resource" })).toBe("Название");
    });

    it("selects all four Russian plural forms including fractions and integer boundaries", async () => {
      await applyLanguage("ru");
      const cases = [
        [0, "задач"],
        [1, "задача"],
        [2, "задачи"],
        [5, "задач"],
        [11, "задач"],
        [21, "задача"],
        [22, "задачи"],
        [25, "задач"],
        [101, "задача"],
        [111, "задач"],
        [0.5, "задачи"],
        [1.5, "задачи"],
        [1_000_000, "задач"],
      ] as const;
      for (const [count, noun] of cases) {
        expect(tn("1 task", "{{count}} tasks", count)).toBe(`${count} ${noun}`);
      }
    });

    it("preserves user content and falls back for missing messages", async () => {
      await applyLanguage("ru");
      expect(i18n.t("<resource>{{name}}</resource>: <date/>", { name: "Launch <QA>" })).toBe(
        "<resource>Launch <QA></resource>: <date/>",
      );
      expect(i18n.t("Not yet translated")).toBe("Not yet translated");
      for (const count of [0, 1, 2, 5, 11, 21, 22, 1.5]) {
        expect(tn("1 missing plural", "{{count}} missing plurals", count)).toBe(
          count === 1 ? "1 missing plural" : `${count} missing plurals`,
        );
      }
    });

    it("switches back to English when selected", async () => {
      await applyLanguage("ru");
      expect(i18n.t("My Account")).toBe("Моя учётная запись");
      await applyLanguage("en");
      expect(i18n.t("My Account")).toBe("My Account");
    });
  });

  describe("German", () => {
    afterEach(async () => {
      await applyLanguage("en");
    });

    it("uses glossary terms and distinguishes labels by meaning", async () => {
      await applyLanguage("de");

      expect(i18n.t("My Account")).toBe("Mein Konto");
      expect(i18n.t("Due date")).toBe("Fälligkeitsdatum");
      expect(i18n.t("Start")).toBe("Ausgangswert");
      expect(i18n.t("Target")).toBe("Zielwert");
      expect(i18n.t("Edit Access")).toBe("Bearbeitungszugriff");
      expect(i18n.t("Edit access")).toBe("Zugriff bearbeiten");
      expect(i18n.t("Pending", { context: "work status" })).toBe("Noch nicht begonnen");
      expect(i18n.t("Pending")).toBe("Ausstehend");
      expect(i18n.t("Title", { context: "person" })).toBe("Position");
      expect(i18n.t("Title", { context: "resource" })).toBe("Titel");
      expect(i18n.t("Return")).toBe("Enter");
      expect(i18n.t("Assign an owner")).toBe("Verantwortliche Person zuweisen");
      expect(i18n.t("Provider")).toBe("Zahlungsanbieter");
      expect(i18n.t("Provider", { context: "email" })).toBe("E-Mail-Anbieter");
    });

    it("selects German plurals at zero, one, fractions, and large counts", async () => {
      await applyLanguage("de");

      for (const count of [0, 0.5, 1, 1.5, 2, 1_000_000]) {
        expect(tn("1 task", "{{count}} tasks", count)).toBe(count === 1 ? "1 Aufgabe" : `${count} Aufgaben`);
      }
    });

    it("preserves user content and rich-text tags and falls back for missing messages", async () => {
      await applyLanguage("de");

      expect(i18n.t("Archive “{{name}}”?", { name: "Launch <QA>" })).toBe("„Launch <QA>“ archivieren?");
      expect(i18n.t("Not yet translated")).toBe("Not yet translated");
      expect(tn("1 missing plural", "{{count}} missing plurals", 3)).toBe("3 missing plurals");
    });

    it("switches back to English when selected", async () => {
      await applyLanguage("de");
      expect(i18n.t("My Account")).toBe("Mein Konto");

      await applyLanguage("en");
      expect(i18n.t("My Account")).toBe("My Account");
    });
  });

  describe("Brazilian Portuguese", () => {
    afterEach(async () => {
      await applyLanguage("en");
    });

    it("renders reviewed Portuguese copy for the pilot workflow", async () => {
      await applyLanguage("pt-BR");

      expect(i18n.language).toBe("pt-BR");
      expect(i18n.t("Home")).toBe("Início");
      expect(i18n.t("New task")).toBe("Nova tarefa");
      expect(i18n.t('New task "{{taskName}}" was created', { taskName: "Call leads" })).toBe(
        'Nova tarefa "Call leads" foi criada',
      );
      expect(i18n.t("Close")).toBe("Fechar");
    });

    it("falls back to English for missing translations including plurals", async () => {
      await applyLanguage("pt-BR");

      expect(i18n.t("Not yet translated")).toBe("Not yet translated");
      expect(tn("1 missing plural", "{{count}} missing plurals", 3)).toBe("3 missing plurals");
    });

    it("renders Portuguese account, navigation, and administration copy", async () => {
      await applyLanguage("pt-BR");

      expect(i18n.t("My Account")).toBe("Minha conta");
      expect(i18n.t("Company Administration")).toBe("Administração da empresa");
      expect(i18n.t("Documents & Files")).toBe("Docs & Arquivos");
      expect(i18n.t("Help")).toBe("Ajuda");
      expect(i18n.t("Sign In")).toBe("Entrar");
      expect(tn("1 member", "{{count}} members", 0)).toBe("0 membros");
      expect(tn("1 member", "{{count}} members", 1)).toBe("1 membro");
      expect(tn("1 member", "{{count}} members", 3)).toBe("3 membros");
      expect(tn("1 member", "{{count}} members", 1_000_000)).toBe("1000000 membros");
      expect(tn("1 result", "{{count}} results", 2)).toBe("2 resultados");
      expect(
        tn("You can request another code in 1 second.", "You can request another code in {{count}} seconds.", 1),
      ).toBe("Você pode solicitar outro código em 1 segundo.");
      expect(
        tn("You can request another code in 1 second.", "You can request another code in {{count}} seconds.", 5),
      ).toBe("Você pode solicitar outro código em 5 segundos.");
      expect(
        i18n.t("Verify this inbox first. Then we’ll send a separate code to <email>{{email}}</email>.", {
          email: "ana@example.com",
        }),
      ).toBe(
        "Verifique esta caixa de entrada primeiro. Depois, enviaremos outro código para <email>ana@example.com</email>.",
      );
    });

    it("renders Portuguese leftover account and onboarding copy", async () => {
      await applyLanguage("pt-BR");

      expect(i18n.t("What's your role?")).toBe("Qual é seu cargo?");
      expect(i18n.t("Add your profile picture")).toBe("Adicione sua foto de perfil");
      expect(i18n.t("Thanks for signing up!")).toBe("Obrigado por se cadastrar!");
      expect(i18n.t("Co-founder & CEO of Operately")).toBe("Cofundador e CEO do Operately");
      expect(i18n.t("Let teammates know what you focus on. You can change this later.")).toBe(
        "Mostre aos colegas qual o seu foco. Você pode alterar isso depois.",
      );
      expect(
        i18n.t("* If you sign in with Google, you must use <email>{{email}}</email>.", { email: "ana@example.com" }),
      ).toBe("* Se você entrar com o Google, use o e-mail <email>ana@example.com</email>.");
    });

    it("renders Portuguese work-management copy", async () => {
      await applyLanguage("pt-BR");

      expect(i18n.t("Create milestone")).toBe("Criar marco");
      expect(i18n.t("Failed to update task due date")).toBe("Falha ao atualizar a data de conclusão da tarefa");
      expect(i18n.t("No discussions yet")).toBe("Nenhuma discussão ainda");
      expect(i18n.t("Your drafts ({{count}})", { count: 3 })).toBe("Seus rascunhos (3)");
      expect(i18n.t("Save as draft")).toBe("Salvar como rascunho");
      expect(i18n.t("Work map view")).toBe("Visualização do mapa de trabalho");
      expect(i18n.t("Discard draft")).toBe("Descartar rascunho");
      expect(i18n.t("Upload files")).toBe("Enviar arquivos");
      expect(i18n.t("{{company}} Work Map", { company: "Acme" })).toBe("Mapa de trabalho de Acme");
      expect(tn("1 item", "{{count}} items", 3)).toBe("3 itens");
      expect(tn("1 completed milestone", "{{count}} completed milestones", 0)).toBe("0 marcos concluídos");
      expect(tn("1 completed milestone", "{{count}} completed milestones", 1)).toBe("1 marco concluído");
      expect(tn("1 completed milestone", "{{count}} completed milestones", 3)).toBe("3 marcos concluídos");
    });

    it("ignores unsupported languages and keeps English", async () => {
      await applyLanguage("nl");

      expect(i18n.language).toBe("en");
      expect(i18n.t("Home")).toBe("Home");
    });

    it("does not select a language from the browser", () => {
      expect(i18n.options.lng).toBe("en");
      expect(i18n.services.languageDetector).toBeUndefined();
      expect(i18n.language).toBe("en");
    });
  });
});

describe.each([true, false])("initialization with TurboUI first: %s", (turboFirst) => {
  afterEach(() => {
    jest.dontMock("../../../turboui/node_modules/i18next");
  });

  it("shares English and loads only the selected language in either import order", async () => {
    await jest.isolateModulesAsync(async () => {
      // Match Vite's deduplication of the shared runtime across both packages.
      const runtime = jest.requireActual<typeof i18n>("i18next");
      jest.doMock("../../../turboui/node_modules/i18next", () => runtime);

      if (turboFirst) jest.requireActual("turboui");
      const app = jest.requireActual<typeof import("./i18n")>("./i18n");
      const turbo = jest.requireActual<typeof import("turboui")>("turboui");

      expect(app.default).toBe(turbo.i18n);
      runtime.addResourceBundle("en", "translation", { "Close|button": "Close dialog" }, true, true);
      expect(runtime.t("Close", { context: "button" })).toBe("Close dialog");
      expect(runtime.language).toBe("en");
      expect(Object.keys(runtime.store.data)).toEqual(["en"]);

      await app.applyLanguage("de");
      expect(turbo.i18n.t("My Account")).toBe("Mein Konto");
      expect(Object.keys(runtime.store.data).sort()).toEqual(["de", "en"]);

      const german = runtime.getResourceBundle("de", "translation");
      await app.applyLanguage("en");
      await app.applyLanguage("de");
      expect(runtime.getResourceBundle("de", "translation")).toBe(german);
      expect(runtime.t("intlDateTime", { val: new Date("2026-01-01T12:00:00Z") })).not.toBe("intlDateTime");
    });
  });
});

it("shares the pending language change between the settings page and the profile refresh", async () => {
  i18n.removeResourceBundle("de", "translation");
  const save = applyLanguage("de");
  const refresh = applyLanguage("de");
  expect(refresh).toBe(save);
  await save;
  expect(i18n.t("My Account")).toBe("Mein Konto");
  await applyLanguage("en");
});

it("ignores a late catalog when the user switches back to English", async () => {
  i18n.removeResourceBundle("fr", "translation");
  const french = applyLanguage("fr");
  await applyLanguage("en");
  await french;
  expect(i18n.language).toBe("en");
});

it("falls back to English if a catalog fails to load and allows another attempt", async () => {
  i18n.removeResourceBundle("es", "translation");
  await applyLanguage("de");
  jest.doMock("./generated/locales/es.json", () => {
    throw new Error("Offline");
  });
  try {
    await applyLanguage("es");
    expect(i18n.language).toBe("en");
    expect(i18n.hasResourceBundle("es", "translation")).toBe(false);
  } finally {
    jest.dontMock("./generated/locales/es.json");
  }

  await applyLanguage("es");
  expect(i18n.t("My Account")).toBe("Mi cuenta");
  await applyLanguage("en");
});
