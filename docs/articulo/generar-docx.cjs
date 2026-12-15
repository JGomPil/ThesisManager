/**
*
 * EXTENSIÓN .cjs y no .js: el package.json de la aplicación declara "type":
 * "module", y este script usa require. Renombrarlo es más barato que reescribirlo
 * en ESM solo para que encaje con la configuración de otra cosa.
 *
 * Genera el manuscrito en Word: docs/articulo/ThesisManager-IEEE-ToE.docx
 *
 * CÓMO SE USA
 *   npm i --no-save docx      (no se añade a package.json: esto no es la app)
 *   node docs/articulo/generar-docx.cjs
 *
 * POR QUÉ UN GENERADOR Y NO UN .docx A SECAS. Porque las figuras cambian
 * -docs/figuras/generar.py las rehace- y el manuscrito tiene que poder
 * rehacerse con ellas sin volver a pegarlas a mano una por una.
 *
 * HASTA CUÁNDO SIRVE: hasta que Javier abra el .docx y empiece a escribir
 * dentro. A partir de ese momento el documento de Word es el bueno y este
 * script solo vale como registro de la primera versión; si se vuelve a
 * ejecutar, machaca el fichero. Por eso escribe con un nombre fijo y avisa.
 *
 * FORMATO: manuscrito para revisión, que es lo que piden en el envío inicial
 * -una columna, a doble espacio, Times 12, Letter- y no la maqueta a dos
 * columnas del PDF final, que la hace la revista.
 */
const fs = require('fs');
const path = require('path');
const {
  Document, Packer, Paragraph, TextRun, ImageRun, Table, TableRow, TableCell,
  WidthType, AlignmentType, HeadingLevel, BorderStyle, ShadingType, LineNumberRestartFormat,
} = require('docx');

const DIR = __dirname;
const FIGS = path.join(DIR, 'figuras');
const SALIDA = path.join(DIR, 'ThesisManager-IEEE-ToE.docx');

const DOBLE = { line: 480, after: 0 };
const SENCILLO = { line: 240, after: 120 };

// --- piezas -----------------------------------------------------------------
const p = (texto, o = {}) => new Paragraph({
  spacing: o.spacing || DOBLE,
  alignment: o.align || AlignmentType.JUSTIFIED,
  indent: o.sangria === false ? undefined : { firstLine: 360 },
  children: trozos(texto, o),
});

/** Permite **negrita**, *cursiva* y ⟦hueco⟧ dentro de una cadena. */
function trozos(texto, o = {}) {
  const base = { font: o.font || 'Times New Roman', size: o.size || 24 };
  const salida = [];
  const re = /(\*\*[^*]+\*\*|\*[^*]+\*|⟦[^⟧]+⟧)/g;
  let i = 0, m;
  while ((m = re.exec(texto)) !== null) {
    if (m.index > i) salida.push(new TextRun({ ...base, text: texto.slice(i, m.index) }));
    const t = m[0];
    if (t.startsWith('**')) salida.push(new TextRun({ ...base, text: t.slice(2, -2), bold: true }));
    else if (t.startsWith('⟦')) salida.push(new TextRun({
      ...base, text: t, bold: true, highlight: 'yellow',
    }));
    else salida.push(new TextRun({ ...base, text: t.slice(1, -1), italics: true }));
    i = m.index + t.length;
  }
  if (i < texto.length) salida.push(new TextRun({ ...base, text: texto.slice(i) }));
  return salida;
}

const h1 = (t) => new Paragraph({
  heading: HeadingLevel.HEADING_1, alignment: AlignmentType.CENTER,
  spacing: { before: 360, after: 180 },
  children: [new TextRun({ text: t, font: 'Times New Roman', size: 24, allCaps: true, bold: true })],
});
const h2 = (t) => new Paragraph({
  heading: HeadingLevel.HEADING_2, spacing: { before: 240, after: 120 },
  children: [new TextRun({ text: t, font: 'Times New Roman', size: 24, italics: true })],
});
const h3 = (t) => new Paragraph({
  heading: HeadingLevel.HEADING_3, spacing: { before: 180, after: 100 },
  children: [new TextRun({ text: t, font: 'Times New Roman', size: 24, italics: true })],
});
const vacio = (alto = 120) => new Paragraph({ spacing: { after: alto }, children: [] });

/** Una figura con su pie. El ancho se fija en 6,3" y el alto sale de la
 *  proporción real del PNG: estirarla sería el defecto más visible de todos. */
function figura(fichero, altoNativo, pie) {
  const ANCHO = 605;                       // puntos; 6,3" a 96 dpi ≈ 605 px
  const alto = Math.round(ANCHO * altoNativo / 1180);
  return [
    new Paragraph({
      alignment: AlignmentType.CENTER, spacing: { before: 240, after: 80 },
      children: [new ImageRun({
        type: 'png', data: fs.readFileSync(path.join(FIGS, fichero)),
        transformation: { width: ANCHO, height: alto },
      })],
    }),
    new Paragraph({
      alignment: AlignmentType.JUSTIFIED, spacing: { after: 240, line: 240 },
      children: trozos(pie, { size: 20 }),
    }),
  ];
}

/** Tabla con el pie arriba y en versalitas, como las de IEEE. */
function tabla(numero, titulo, cabeceras, filas, anchos) {
  const total = anchos.reduce((a, b) => a + b, 0);
  const celda = (texto, { negrita = false, fondo = null } = {}, ancho) => new TableCell({
    width: { size: ancho, type: WidthType.DXA },
    shading: fondo ? { type: ShadingType.CLEAR, fill: fondo, color: 'auto' } : undefined,
    margins: { top: 60, bottom: 60, left: 90, right: 90 },
    children: [new Paragraph({
      spacing: { line: 240, after: 0 },
      children: [new TextRun({ text: texto, font: 'Times New Roman', size: 18, bold: negrita })],
    })],
  });
  return [
    new Paragraph({
      alignment: AlignmentType.CENTER, spacing: { before: 280, after: 20, line: 240 },
      children: [new TextRun({ text: `TABLE ${numero}`, font: 'Times New Roman', size: 20 })],
    }),
    new Paragraph({
      alignment: AlignmentType.CENTER, spacing: { after: 120, line: 240 },
      children: [new TextRun({ text: titulo, font: 'Times New Roman', size: 20, allCaps: true })],
    }),
    new Table({
      columnWidths: anchos,
      width: { size: total, type: WidthType.DXA },
      rows: [
        new TableRow({
          tableHeader: true,
          children: cabeceras.map((t, i) => celda(t, { negrita: true, fondo: 'EDF1F5' }, anchos[i])),
        }),
        ...filas.map((fila) => new TableRow({
          children: fila.map((t, i) => celda(t, {}, anchos[i])),
        })),
      ],
    }),
    vacio(200),
  ];
}

const lista = (items) => items.map((t) => new Paragraph({
  spacing: { line: 360, after: 60 }, indent: { left: 460, hanging: 240 },
  alignment: AlignmentType.JUSTIFIED,
  children: trozos(t),
}));

// --- el manuscrito ----------------------------------------------------------
const cuerpo = [];
const add = (...xs) => xs.flat().forEach((x) => cuerpo.push(x));

// Portada
add(new Paragraph({
  alignment: AlignmentType.CENTER, spacing: { after: 240, line: 300 },
  children: [new TextRun({
    text: 'Supervision Is a Relation, Not a Role: Design and Multiyear Evaluation '
        + 'of a Zero-Cost Platform for Undergraduate, Master’s, and Doctoral Projects',
    font: 'Times New Roman', size: 32, bold: true,
  })],
}));
add(new Paragraph({
  alignment: AlignmentType.CENTER, spacing: { after: 60, line: 240 },
  children: [new TextRun({ text: 'Javier Gómez Pilar', font: 'Times New Roman', size: 24 })],
}));
add(new Paragraph({
  alignment: AlignmentType.CENTER, spacing: { after: 60, line: 240 },
  children: trozos('Biomedical Engineering Group, University of Valladolid, Valladolid, Spain '
    + '⟦PENDIENTE: afiliación completa, y CIBER-BBN si procede⟧', { size: 20 }),
}));
add(new Paragraph({
  alignment: AlignmentType.CENTER, spacing: { after: 240, line: 240 },
  children: trozos('ORCID 0000-0001-7882-7890  ·  ⟦correo de contacto⟧', { size: 20 }),
}));
add(new Paragraph({
  alignment: AlignmentType.CENTER, spacing: { after: 360, line: 240 },
  children: trozos('Manuscript for review. Word count: ⟦contar al cerrar⟧. Figures: 5. Tables: 5.',
    { size: 18 }),
}));

// Resumen estructurado
add(h1('Abstract'));
add(p('⟦IEEE Transactions on Education exige resumen estructurado; comprobar los epígrafes exactos '
    + 'en la guía de autores vigente antes de enviar.⟧', { spacing: SENCILLO, sangria: false }));
const resumen = [
  ['Contribution', 'This paper presents and evaluates a supervision platform whose authorization '
    + 'model attaches every permission to the relation between a person and a project rather than '
    + 'to a global role, and reports a multiyear study that pairs, within the same projects, what '
    + 'participants perceived about the platform with what objectively happened to their work. '
    + 'The study also contributes an event-level description of how the expected completion date '
    + 'of student projects actually evolves, a trajectory that conventional records cannot '
    + 'reconstruct.'],
  ['Background', 'Research groups supervise undergraduate final-year projects, master’s '
    + 'theses, and doctoral theses concurrently, and the same person is routinely a supervisor in '
    + 'one project and a student in another. Published platforms for managing such projects assume '
    + 'global roles and are evaluated with acceptance questionnaires shortly after deployment.'],
  ['Research questions', 'RQ1: How does a delay develop — when does the expected end date '
    + 'first move, how often does it move, and does that anticipate the outcome? RQ2: How do '
    + 'students and supervisors rate usability and perceived usefulness, and do the roles differ? '
    + 'RQ3 (primary): Do perception and process agree within the same projects? RQ4 (secondary): '
    + 'How do outcomes compare with pre-platform cohorts of the same group?'],
  ['Methodology', 'Observational cohort study in one research group over three academic years, '
    + 'with a within-cohort analysis of event-level process data and a secondary historical '
    + 'comparison. Timeliness is derived from the platform’s own change history rather than '
    + 'from its current state. Perception is measured at project closure with the System Usability '
    + 'Scale and five usefulness items derived from UTAUT. Six hypotheses and the complete analysis '
    + 'plan were fixed and published in a public repository before the first response existed.'],
  ['Findings', '⟦R1: tres o cuatro frases, una por pregunta, escritas al final⟧'],
];
resumen.forEach(([k, v]) => add(new Paragraph({
  spacing: { line: 300, after: 120 }, alignment: AlignmentType.JUSTIFIED,
  children: [new TextRun({ text: `${k}—`, font: 'Times New Roman', size: 22, italics: true }),
             ...trozos(v, { size: 22 })],
})));
add(new Paragraph({
  spacing: { line: 300, after: 240 }, alignment: AlignmentType.JUSTIFIED,
  children: [new TextRun({ text: 'Index Terms—', font: 'Times New Roman', size: 22, italics: true }),
             new TextRun({ text: 'Academic supervision, capstone projects, doctoral education, '
               + 'educational technology, final year projects, learning analytics, open-source '
               + 'software, usability.', font: 'Times New Roman', size: 22 })],
}));

// I. INTRODUCTION
add(h1('I. Introduction'));
add(p('Supervising academic projects is teaching work for which nobody is allocated time. In a '
  + 'single term one supervisor in an experimental research group may carry four undergraduate '
  + 'projects with June deadlines, two master’s theses with a deposit date, and a doctoral '
  + 'candidate in her third year. The state of each lives in a mixture of email threads, a shared '
  + 'spreadsheet, and memory.', { sangria: false }));
add(p('Two consequences are familiar. The first is coordination: deadlines noticed late, '
  + 'agreements nobody recorded, uncertainty about which version of a document is current. The '
  + 'second is less visible while it is happening and is the one that motivated this work: the '
  + 'group accumulates no memory of its own supervision. Two years after a project ends, nobody '
  + 'can answer how long these projects normally take, how often the expected end date moved and '
  + 'by how much, or why a particular student stopped coming. The data were not lost; they were '
  + 'never written down. A record that keeps only the current state of each project answers '
  + '"where are we now" and destroys the answer to "how did we get here" every time it is updated.'));
add(p('A third problem is specific to research groups. Academic relationships there are neither '
  + 'mutually exclusive nor global: a postdoctoral researcher co-supervises a master’s thesis '
  + 'while finishing her own doctorate; a doctoral candidate tutors an undergraduate project. '
  + 'Software that treats "role" as a property of a person must then either grant that person the '
  + 'union of all privileges — so the doctoral candidate can read supervision notes written '
  + 'about her peers — or require two accounts for one human being. Both are observed in '
  + 'practice, and both are the same modeling error.'));

add(h2('A. Contribution'));
add(p('This paper makes three contributions.', { sangria: false }));
add(lista([
  '1)\tA design principle with a pedagogical justification rather than a merely technical one: '
  + 'authorization that follows the relation between a person and a project. Section III-A argues '
  + 'that this is a claim about how supervision works, and shows what it makes possible that a '
  + 'global-role model does not.',
  '2)\tAn instrumented deployment: a platform that records the history of the process it manages '
  + 'and not only its current state, so that its own effectiveness can be questioned afterwards. '
  + 'The decision is cheap on the day it is taken and cannot be taken retroactively.',
  '3)\tEvidence of a kind that is rarely available: a multiyear study that relates, within the '
  + 'same projects, perceived usefulness and objective process outcomes, with six hypotheses and '
  + 'the full analysis plan pre-specified in a public repository before any response existed.',
]));
add(p('The platform is open source under the MIT license, deployable at zero marginal cost, and '
  + 'archived in a public repository with a persistent identifier ⟦DOI de Zenodo⟧. This paper is '
  + 'therefore about the design decisions and their evaluation, not about the software as an '
  + 'artifact.'));

add(h2('B. Research questions and hypotheses'));
add(p('RQ1 (how a delay develops). Not how large the delay is, but how it arrives: when the '
  + 'expected end date first moves, how many times it moves, and whether that anticipates the '
  + 'outcome.', { sangria: false }));
add(p('RQ2 (perception). How do students and supervisors rate the usability and the perceived '
  + 'usefulness of the platform, and do the two roles differ?'));
add(p('RQ3 (the bridge, and the primary question). Do perception and process agree? Are the '
  + 'projects whose participants perceive more usefulness also the ones that slip less and finish '
  + 'more often?'));
add(p('RQ4 (secondary). How do outcome and timeliness compare with pre-platform cohorts of the '
  + 'same group and the same project types?'));
add(p('RQ3 is the question this study exists for. Studies measuring the usability of an '
  + 'educational tool are numerous, and so are studies reporting completion rates; what is seldom '
  + 'possible is to cross the two on the same projects, because whoever administers the '
  + 'questionnaire rarely holds the process data and whoever holds the process data rarely '
  + 'administers a questionnaire. Here both come from the same database, project by project. A '
  + 'negative answer would be the more consequential one: it would question the widespread '
  + 'practice of evaluating educational tools with satisfaction questionnaires alone.'));
add(p('Table I states the six hypotheses, each with the test that will decide it. They were '
  + 'written before any data existed, and the pre-specified interpretation of H5 — including '
  + 'what would falsify it — is stated there rather than chosen afterwards.'));
add(tabla('I', 'Hypotheses and pre-specified tests',
  ['', 'Prediction', 'Test', 'Effect size'],
  [
    ['H1', 'Among projects whose expected end date moved, the first move occurs before the midpoint '
      + 'of the originally planned duration', 'One-sample Wilcoxon of the relative position against 0.5',
      'r; median with CI'],
    ['H2a', 'The number of postponements is positively associated with total slippage',
      'Spearman', 'ρ with bootstrap CI'],
    ['H2b', 'Projects postponed twice or more end in non-completion more often',
      'Fisher exact test on a 2×2 table', 'Cramér V; risk ratio'],
    ['H3', 'Mean SUS is at or above the published benchmark of 68',
      'One-sample test against 68', 'd; 95% CI of the mean'],
    ['H4', 'Supervisors report higher perceived usefulness than students',
      'Mann–Whitney; then item by item with Holm correction', 'r'],
    ['H5', 'Perceived usefulness and objective timeliness do NOT reach a moderate association '
      + '(|ρ| < 0.30). Pre-specified reading: if the CI excludes ρ = 0.50, satisfaction '
      + 'does not substitute for process measurement; if a moderate association appears, H5 is '
      + 'falsified and the paper says so',
      'Spearman at project level, bootstrap CI', 'ρ; counts in the four quadrants of Fig. 5'],
    ['H6', 'Exploratory: projects in the top tertile of use intensity slip less than those in the '
      + 'bottom tertile', 'Kruskal–Wallis by tertile', 'ε²'],
  ],
  [700, 3900, 2900, 1700]));

// II. BACKGROUND
add(h1('II. Background'));
add(h2('A. Supervision as a teaching activity'));
add(p('⟦PENDIENTE: dos o tres párrafos con 3–5 referencias de docencia. Qué buscar: (a) la '
  + 'supervisión de trabajos de fin de grado y de tesis como actividad docente y su carga, (b) '
  + 'abandono y demora en estudios de doctorado, (c) trabajos que midan plazos y desenlaces. El '
  + 'hueco que hay que dejar señalado al final: casi todo lo publicado mide percepción, en un '
  + 'momento, y no proceso a lo largo del tiempo.⟧', { sangria: false }));

add(h2('B. Platforms for managing student projects, and the global-role assumption'));
add(p('Systems for managing final-year projects and theses have been described repeatedly over '
  + 'the last fifteen years [6]–[10]. They converge on a common shape: an institutional '
  + 'deployment, and an authorization model based on global roles — typically student, '
  + 'supervisor, panel member, and administrator — each with a fixed set of functions. Their '
  + 'reported evaluations concentrate on acceptance and perceived usefulness of a prototype '
  + 'shortly after deployment, and the published descriptions do not address the case of one '
  + 'person holding several of those roles at once.', { sangria: false }));
add(p('Two further gaps matter here. Replication cost is rarely discussed, although it is the '
  + 'actual adoption barrier for a group without funding or technical support. And these systems '
  + 'are evaluated as systems — is it usable, is it accepted — rather than as '
  + 'interventions in a process whose outcomes could be measured. The present study is designed '
  + 'around that second gap.'));

add(h2('C. Measuring usability and perceived usefulness'));
add(p('The System Usability Scale (SUS) [1] is a ten-item questionnaire with alternating polarity, '
  + 'scored from 0 to 100, whose interpretation is supported by large normative samples: a mean of '
  + '68 is the conventional reference point, and adjective anchors have been derived empirically '
  + '[2]. Its psychometric behavior has been reviewed extensively [4], [5]. Perceived usefulness '
  + 'is measured here with five items adapted from the Unified Theory of Acceptance and Use of '
  + 'Technology [3], worded separately for each role, because what a supervisor and a student find '
  + 'useful in a supervision platform is not the same thing.', { sangria: false }));

// III. THE INTERVENTION
add(h1('III. Design of the intervention'));
add(h2('A. Principle 1: authorization follows the relation, not the person'));
add(p('There is no global role in the platform. Participation is a record relating a person, a '
  + 'project, and an academic function, with its own start and end dates, and every authorization '
  + 'question is asked of that relation. A person’s capabilities in a project are the union '
  + 'of her active functions in that project, with per-record exceptions.', { sangria: false }));
add(p('The pedagogical content of the decision is easiest to see in an example (Fig. 1). Suppose M. '
  + 'supervises undergraduate project P1, co-supervises master’s thesis P2, and is the '
  + 'doctoral candidate of thesis P3. In P1 she may edit the plan, record meetings, and read '
  + 'private supervision notes. In P2 the same, unless the principal supervisor restricted her. In '
  + 'P3 she may write her own tasks, convene meetings, and write the academic content of her own '
  + 'thesis — and she may not alter its status, its official dates, or her supervisors’ '
  + 'judgment of her progress, nor read anything belonging to anyone else in P1 or P2. None of '
  + 'this is a special case: it is the same rules applied to different records.'));
add(figura('figura-1-permisos.png', 742,
  'Fig. 1. Authorization follows the relation. The same account holds three academic functions at '
  + 'once, and each resolves to a different set of capabilities: a co-supervisor differs from the '
  + 'principal supervisor in exactly one of them, and the student has genuine write access to her '
  + 'own planning and to the academic content of her thesis, and none to its official record. No '
  + 'case shown is a special case in the system.'));
add(p('Three consequences make this a design principle worth reporting rather than a schema '
  + 'detail. A change of supervisor is recorded rather than overwritten, because participation has '
  + 'dates, so the question "who was supervising when this went wrong?" has an answer. A person '
  + 'who leaves the group loses access to the projects she left and keeps the record of having '
  + 'been in them, which is what supervision actually requires and what a global role expresses '
  + 'badly. And the model degrades honestly: someone with no participation in a project sees '
  + 'nothing, with no special-case code to audit.'));

add(h2('B. Principle 2: what is promised is what is enforced'));
add(p('A platform that tells a student "your supervisor cannot see this" makes a claim the student '
  + 'cannot verify. The design treats such claims as testable propositions.', { sangria: false }));
add(p('All application code is public and runs in the user’s browser with a public key, so no '
  + 'authorization decision can be taken there: hiding a control is usability, never protection. '
  + 'Every access rule is therefore a row-level security policy in the database, and the '
  + 'repository contains 244 labeled assertions, executed against a disposable database on every '
  + 'deployment, each of which assumes an identity and then asserts what that person can and '
  + 'cannot read or write. A live installation can be checked with a single query returning 32 '
  + 'pass/fail rows.'));
add(p('The rule that best illustrates the approach is the one deliberate asymmetry in the system: '
  + 'a supervisor can see when each of her active students last used the platform, an '
  + 'administrator can see this for anyone in the group, and a student cannot see it for her '
  + 'supervisor. Implementing it required storing that timestamp in a separate table rather than '
  + 'as a column of the profile, because row-level security filters rows and not columns while a '
  + 'student may legitimately read her supervisor’s profile.'));
add(p('This matters to the evaluation and not only to the engineering. Section IV asks '
  + 'participants to rate a tool whose privacy behavior they were told about; if those statements '
  + 'were not true, the measurement would be of something else.'));

add(h2('C. Principle 3: record the process so that it can be questioned later'));
add(p('Three decisions turn the platform into an instrument on the process it supports (Fig. 2).',
  { sangria: false }));
add(p('First, the history of each project. A conventional schema stores current state, so moving '
  + 'an expected end date from June to September erases June. Here a trigger writes one record per '
  + 'change of state, expected date, actual end, defense date, and progress, storing states by '
  + 'immutable code rather than by editable name. This is the only defect of such a system that '
  + 'cannot be repaired later: a missing column can be added and populated tomorrow, whereas a '
  + 'time series that was never written cannot be reconstructed, not even from a backup. The '
  + 'variables in Section IV-C that depend on it are marked there.'));
add(p('Second, how and why each project ended: a closed list of eight closure reasons rather than '
  + 'free text, which yields four unmatchable spellings of "dropped out", and a grade attached to '
  + 'a person’s participation rather than to the project, since a project may have two '
  + 'students.'));
add(p('Third, an end-of-project questionnaire, described in Section IV-D, triggered by the project '
  + 'reaching a terminal state rather than by a calendar date, so that every project is asked at '
  + 'the same point in its own life rather than at the same point in the researcher’s.'));
add(figura('figura-2-registro.png', 470,
  'Fig. 2. The life of a project and what is recorded at each step. The top row is common to any '
  + 'supervision platform; the bottom row is what makes it possible to ask, years later, whether '
  + 'the platform helped — and it only works if it was switched on from the beginning.'));

add(h2('D. What the platform does, and what it costs'));
add(p('Briefly, since it is not the contribution: configurable project types carrying their own '
  + 'rules (expected duration, whether a defense or a deposit is required, how many supervisors '
  + 'are allowed, how many students may share a project) and their own task templates; '
  + 'participation with any number of supervisors, co-supervisors, students, and collaborators; '
  + 'planning with tasks, dependencies, milestones, a board, and a timeline; meetings with '
  + 'attendance, minutes, and agreements convertible into tasks; private supervision notes in a '
  + 'separate table with its own policy; deliverables with versions, review dates, and threaded '
  + 'comments; notifications in the application and by push; and two separate progress figures '
  + '— the supervisor’s academic judgment and the mechanical percentage of completed '
  + 'tasks — the second of which is never presented as the first.', { sangria: false }));
add(p('The platform is a single-page application served as static files, talking to a managed '
  + 'PostgreSQL database over a generated interface. There is no application server to patch, '
  + 'scale, or pay for. A group clones the repository, creates a free database project, pastes one '
  + 'generated installation script, sets two public values, and enables static hosting. The '
  + 'marginal cost of the deployment reported here has been zero since November 2026. For an '
  + 'evaluation this is not a footnote: it determines who could adopt the intervention if it works.'));

// IV. METHOD
add(h1('IV. Method'));
add(h2('A. Design'));
add(p('Observational cohort study with two comparisons: a within-cohort analysis of event-level '
  + 'process data, which carries RQ1, RQ3, and the exploratory H6; and a secondary historical '
  + 'comparison against pre-platform cohorts of the same group and the same project types (RQ4). '
  + 'It is not a trial. Randomly assigning students to supervision with or without the platform is '
  + 'both impracticable and ethically questionable, and the paper says so rather than implying an '
  + 'experiment.', { sangria: false }));
add(p('The secondary comparison is reported as secondary for three stated reasons, decided in '
  + 'advance rather than after seeing it. It rests on recall rather than record, and the variable '
  + 'that matters most — the originally expected end date — is precisely the one that '
  + 'was never written down for earlier cohorts, so comparing a recorded value with a '
  + 'reconstructed one favors the present systematically. It is confounded by topic, funding, '
  + 'people, and a pandemic. And with the available sample it has power only against very large '
  + 'differences, which in this setting would be more suspicious than persuasive.'));
add(p('The unit of analysis is the project for RQ1, RQ3, and RQ4, and the person for RQ2, since a '
  + 'project with two students yields two responses. Inclusion: projects of the undergraduate, '
  + 'master’s, and doctoral types belonging to the group, started within the study period and '
  + 'in a terminal state at the data cutoff, not deleted. Exclusions, fixed in advance: '
  + 'internal-student academy projects, which follow a different arrangement with no comparable '
  + 'deadlines, and demonstration projects. A closed project with no recorded closure reason '
  + 'enters the analysis with that value missing and is not recoded as completed by default. Data '
  + 'cutoff: 30 September 2029, so that a full academic year is included.'));
add(figura('figura-3-diseno.png', 720,
  'Fig. 3. Study design and flow of projects. Boxes with a dashed outline are filled at the data '
  + 'cutoff. Exclusions leave the cohort rather than passing through it, and every box is counted, '
  + 'so no project is dropped silently. The timeline shows the sequence that makes '
  + 'pre-specification verifiable: the protocol was published before the first response existed.'));

add(h2('B. Context and participants'));
add(p('One biomedical engineering research group at a Spanish public university, supervising '
  + 'undergraduate final-year projects, master’s theses, and doctoral theses. The platform '
  + 'has been in production use in the group since November 2026 and is the group’s only '
  + 'record of supervision; it was not introduced for the purpose of this study and participation '
  + 'in the study is not a condition of using it. ⟦R2: número de personas y de trabajos por tipo y '
  + 'curso, y la tabla de características de la muestra (Tabla III).⟧', { sangria: false }));

add(h2('C. Variables'));
add(p('Table II lists every variable with its source. A variable not in that table does not exist '
  + 'for this study, however obvious it may seem. The three marked with a dagger could not be '
  + 'computed from a conventional record: they come from the change history described in Section '
  + 'III-C, and Fig. 4 defines them.', { sangria: false }));
add(tabla('II', 'Variables and their provenance',
  ['Variable', 'Source', 'Note'],
  [
    ['Outcome', 'Closure reason, a closed list of eight values',
      'Grouped into three, decided in advance: completed, not completed, continued elsewhere'],
    ['Relative position of the first postponement †',
      'Change history of the expected end date, with timestamps',
      'The variable of H1. 0 is the first day; 1 is the original deadline; above 1 means the date '
      + 'moved when the project was already late'],
    ['Number of postponements †', 'Change history of the expected end date',
      'The variable of H2, dichotomized at two before any data were seen so that the cut is not '
      + 'chosen for convenience'],
    ['Total slippage †', 'Actual end date minus the first expected end date ever recorded',
      'In days. The current record has already been moved, so this is knowable only from the history'],
    ['Duration', 'Actual end minus start', 'In months'],
    ['Grade', 'Participation record',
      'Secondary and descriptive only: the grade is set by the supervisor, who is an interested party'],
    ['SUS (0–100)', 'Ten raw items',
      'Stored raw on the 1–5 scale; the sign correction of negatively worded items is applied '
      + 'when scoring, never when storing'],
    ['Perceived usefulness', 'Five items, 1–5',
      'Reported item by item and as a mean; the mean alone hides that two items may move in '
      + 'opposite directions'],
    ['Role', 'Respondent role',
      'Student or supervisor; the five usefulness items are worded differently for each, deliberately'],
    ['Response rate', 'Eligible against answered',
      'Reported always, overall and by outcome'],
    ['Use index', 'Six classes of timestamped artifact per month of project life',
      'Tasks, meetings, agreements, submissions, comments, template use; analyzed in tertiles'],
  ],
  [2200, 3000, 4000]));
add(figura('figura-4-trayectoria.png', 700,
  'Fig. 4. What is measured about a delay, and why it needs a history. Schematic. A conventional '
  + 'record keeps only the current value of the expected end date and therefore yields C alone; A '
  + 'and B exist only because every earlier value was written down as it changed. H1 concerns A '
  + 'and H2 concerns B.'));
add(p('One limitation belongs here rather than in the discussion, because it shaped the design. '
  + 'The platform does not record sessions. It keeps a single timestamp per person, the most '
  + 'recent access, with no history — a privacy decision taken before this study was '
  + 'conceived. Intensity of use is therefore measured through the artifacts the work leaves '
  + 'behind and not through visits, and the study cannot answer how often the application was '
  + 'opened or for how long. Recording that would let a supervisor reconstruct a doctoral '
  + 'candidate’s working hours, which was judged a worse outcome than a coarser research '
  + 'instrument.'));

add(h2('D. Instruments'));
add(p('When a project reaches a terminal state, its student and its supervisors are each invited, '
  + 'through the platform itself, to answer the Spanish version of the ten-item SUS [1], five '
  + 'usefulness items derived from UTAUT [3] and worded for their role, and one open question. The '
  + 'invitation is addressed to the participant and not to the project: a project with two '
  + 'students produces two independent invitations.', { sangria: false }));
add(p('Three properties of the instrument as deployed bear on validity. Responses are stored raw. '
  + 'They are write-once: the table has no update or delete policy for anyone, including '
  + 'administrators, so a response cannot be revised after the fact, by the respondent or by the '
  + 'researcher. And a supervisor cannot see her student’s response, nor whether she '
  + 'answered; only aggregate figures are available to the group administrator, through a function '
  + 'that returns counts and never rows. The questionnaire is offered after the grade has been '
  + 'set, which removes the most obvious incentive to answer favorably, though not social '
  + 'desirability in general (Section VI-B).'));

add(h2('E. Procedure and pre-specification'));
add(p('The protocol — research questions, hypotheses, variables, analysis plan, and consent '
  + 'text — was fixed on 15 December 2026, before the first questionnaire response existed, '
  + 'and published in the project’s public repository. The protocol and the database change '
  + 'that creates the response table are adjacent commits in a public history, so the sequence is '
  + 'verifiable rather than merely asserted. Any later change to the protocol is recorded in the '
  + 'same document with its date and reason; ⟦R3: enumerar aquí los cambios habidos, si los hay, o '
  + 'decir que no hubo ninguno⟧.', { sangria: false }));

add(h2('F. Analysis plan'));
add(p('The tests are those of Table I, in that order, and nothing else; any additional analysis is '
  + 'labeled exploratory in Section V. Four decisions were taken in advance to keep them from '
  + 'being taken later. Tests are non-parametric from the outset, because slippage is strongly '
  + 'right-skewed and inspecting the distribution in order to choose the test is choosing the test '
  + 'by its result. For H5, responses from the same project are averaged, and the analysis is '
  + 'repeated separately by role as a sensitivity check, with both versions reported. Multiple '
  + 'comparisons are corrected with the Holm procedure within each family — the five '
  + 'usefulness items are one family, the correlations of H5 another — and not across '
  + 'families. Nothing is imputed: the number missing is reported for every variable, as is the '
  + 'response rate by outcome, which is where the bias of non-responding dropouts would appear. '
  + 'Cronbach alpha is reported for the SUS and for the usefulness items; the export query '
  + 'therefore returns raw items, since alpha cannot be computed from a mean.', { sangria: false }));

add(h2('G. Ethics and data protection'));
add(p('The study was submitted to the Research Ethics Committee of the University of Valladolid '
  + '⟦PENDIENTE: número y fecha de la aprobación⟧. Routine supervision data are collected under '
  + 'the institution’s public-interest mission; what required approval is the change of '
  + 'purpose to research. Consent for the questionnaire is recorded in the platform in a column '
  + 'constrained so that a response without consent cannot exist. No published query returns names '
  + 'or project titles — a title identifies the topic and, with it, the person — and no '
  + 'cell with fewer than five people is reported.', { sangria: false }));

// V. RESULTS
add(h1('V. Results'));
add(p('⟦Esta sección se rellena con los datos cerrados a 30-9-2029. Cada hueco dice de dónde sale: '
  + 'las consultas están escritas en docs/EXPORTACION.md y se ejecutan contra el esquema en cada '
  + 'despliegue, así que no se habrán podrido.⟧', { sangria: false }));
add(h2('A. Sample'));
add(p('⟦R4: trabajos incluidos por tipo y curso; respuestas por papel; tasa de respuesta global y '
  + 'POR DESENLACE (EXPORTACION.md §9.3), que es donde se ve el sesgo de que quien abandona no '
  + 'contesta. Los números van también en la Fig. 3.⟧', { sangria: false }));
add(tabla('III', 'Characteristics of the included projects',
  ['', 'Undergraduate', 'Master’s', 'Doctoral', 'All'],
  [
    ['Projects closed in the period', '—', '—', '—', '—'],
    ['Completed, n (%)', '', '', '', ''],
    ['Not completed, n (%)', '', '', '', ''],
    ['Continued elsewhere, n (%)', '', '', '', ''],
    ['Duration, months, median (IQR)', '', '', '', ''],
    ['Total slippage, days, median (IQR)', '', '', '', ''],
    ['Postponed at least once, n (%)', '', '', '', ''],
  ],
  [3400, 1450, 1450, 1450, 1450]));
add(h2('B. RQ1: how a delay develops'));
add(p('⟦R5: la posición relativa del primer aplazamiento (mediana e IC, y el contraste de H1 '
  + 'contra 0,5); el número de aplazamientos y su correlación con el retraso total (H2a); y la '
  + 'tabla 2×2 de dos o más aplazamientos contra desenlace (H2b). Si H2b se sostiene, decirlo en '
  + 'la forma en que un director lo pueda usar: con qué frecuencia acabó mal un trabajo que había '
  + 'aplazado dos veces.⟧', { sangria: false }));
add(h2('C. RQ2: usability and perceived usefulness'));
add(p('⟦R6: SUS medio con IC del 95 % y el contraste contra 68 (H3); el adjetivo del baremo; SUS y '
  + 'utilidad por papel con Mann–Whitney (H4); los cinco ítems uno a uno con Holm; alfa de '
  + 'Cronbach de las dos escalas. Consultas: EXPORTACION.md §9.1 y §9.2.⟧', { sangria: false }));
add(tabla('IV', 'Usability and perceived usefulness, by role',
  ['', 'Students', 'Supervisors', 'Difference', 'p (Holm)'],
  [
    ['n responses', '', '', '—', '—'],
    ['SUS, mean (95% CI)', '', '', '', ''],
    ['Usefulness, mean of five items', '', '', '', ''],
    [' Tracking the project', '', '', '', ''],
    [' Meeting deadlines', '', '', '', ''],
    [' Communication', '', '', '', ''],
    [' Working autonomously', '', '', '', ''],
    [' Would recommend it', '', '', '', ''],
    ['Cronbach α (SUS / usefulness)', '', '', '—', '—'],
  ],
  [3400, 1500, 1500, 1400, 1400]));
add(h2('D. RQ3: do perception and process agree?'));
add(p('⟦R7: la matriz de correlaciones de Spearman con IC bootstrap (utilidad y SUS contra '
  + 'retraso, duración e índice de uso) a nivel de trabajo, y el recuento de los cuatro cuadrantes '
  + 'de la Fig. 5. Decir explícitamente si H5 se sostiene o queda falsada, con esas palabras.⟧',
  { sangria: false }));
add(figura('figura-5-puente.png', 660,
  'Fig. 5. The primary analysis. One point per project; the counts in each quadrant are reported '
  + 'with the correlation. The two discordant quadrants are the point of the study: a tool can be '
  + 'liked and change nothing, or be resented and still help.'));
add(h2('E. RQ4: comparison with pre-platform cohorts (secondary)'));
add(p('⟦R8: desenlace por cohorte y retraso por cohorte, con sus tamaños del efecto, y la '
  + 'advertencia de §IV-A repetida en una frase. Si la línea base no llegó a recogerse, se dice '
  + 'aquí y se retira RQ4 del resumen.⟧', { sangria: false }));
add(tabla('V', 'Outcome by cohort (secondary analysis)',
  ['Outcome', 'Pre-platform', 'With platform', 'Cramér V (95% CI)'],
  [
    ['Completed', '', '', ''],
    ['Not completed', '', '', ''],
    ['Continued elsewhere', '', '', ''],
  ],
  [3000, 2200, 2200, 1800]));
add(h2('F. Open responses'));
add(p('⟦R9: categorías temáticas con su recuento y dos o tres citas por categoría, traducidas y '
  + 'sin nada que identifique a nadie. Consulta: EXPORTACION.md §9.4.⟧', { sangria: false }));

// VI. DISCUSSION
add(h1('VI. Discussion'));
add(p('⟦R10: la discusión se escribe con los resultados delante. Lo que sí queda fijado aquí y '
  + 'ahora es qué significará cada desenlace posible, para no racionalizarlo después:⟧',
  { sangria: false }));
add(lista([
  '•\t⟦Si RQ1 muestra que el retraso se anuncia pronto y H2b se sostiene⟧: la contribución '
  + 'práctica es una regla de aviso, utilizable con o sin esta plataforma, y conviene enunciarla '
  + 'en esos términos.',
  '•\t⟦Si RQ2 es alta y RQ3 no encuentra asociación⟧: el resultado más incómodo y el más '
  + 'interesante. La herramienta gusta y no mueve el proceso; es un argumento contra evaluar '
  + 'herramientas docentes solo con cuestionarios de satisfacción, y se dice sin suavizarlo.',
  '•\t⟦Si RQ3 sí encuentra asociación⟧: H5 queda falsada, se dice con esas palabras, y la '
  + 'discusión se ocupa de la dirección de la causalidad, que este diseño no puede establecer.',
  '•\t⟦Si nada se mueve⟧: se publica igual. El valor queda en el instrumento, en el método y '
  + 'en la descripción de trayectorias, que no dependen de que el efecto exista.',
]));
add(h2('A. Limitations and threats to validity'));
add(lista([
  '1)\tSelf-selection of supervisors. Whoever adopts a tracking platform was probably already '
  + 'supervising more methodically, so part of any difference in favor belongs to the supervisor '
  + 'and not to the tool. It cannot be removed; it is declared, and adjusted for by supervisor if '
  + 'the sample allows.',
  '2)\tThe researcher is an interested party, supervises many of the projects, and administers the '
  + 'group. This is the most serious threat and it has no technical fix. Four partial mitigations '
  + 'are in place and verifiable: the instrument is published rather than homemade; the '
  + 'questionnaire is answered after the grade is set; responses cannot be edited or deleted by '
  + 'anyone, including the researcher; and the hypotheses and analysis plan were published before '
  + 'any data existed.',
  '3)\tA fragile historical comparison, for the three reasons given in Section IV-A. RQ4 remains '
  + 'association and not causation, in those words, in the abstract.',
  '4)\tSocial desirability. Respondents are supervised by the person who administers the group. '
  + 'Mitigated in part — items ask about the system and not about people, the grade is '
  + 'already set, supervisors see nothing — but not eliminated.',
  '5)\tMissing data are not missing at random: the person who abandons a project is precisely the '
  + 'person who does not answer. The response rate is therefore reported by outcome and not only '
  + 'overall.',
  '6)\tA variable measured because it exists. Grades are recorded, but measuring a tool’s '
  + 'effectiveness with a grade awarded by the tool’s user is circular; grades are reported '
  + 'descriptively and never as an effectiveness measure.',
  '7)\tA single group, so external validity is limited by design. What transfers is not an effect '
  + 'size but the instrument and the method, both public and deployable at no cost.',
]));

// VII. CONCLUSION
add(h1('VII. Conclusion'));
add(p('⟦R11: tres párrafos, escritos al final. El primero responde a las cuatro preguntas en una '
  + 'frase cada una. El segundo defiende lo que queda en pie salgan como salgan los resultados: '
  + 'que una plataforma de supervisión puede registrar su propio proceso lo bastante bien como '
  + 'para que después se pueda dudar de ella; que eso cuesta poco el día que se decide y no se '
  + 'puede decidir a posteriori; y que los permisos por relación sostienen sin trucos el caso que '
  + 'rompe a los de rol global. El tercero, lo que haría falta a continuación: más grupos, y el '
  + 'instrumento ya está disponible para que lo hagan.⟧', { sangria: false }));

add(h1('Acknowledgment'));
add(p('⟦PENDIENTE: financiación del grupo si procede, y las personas que probaron la plataforma.⟧',
  { sangria: false }));

add(h1('References'));
const refs = [
  'J. Brooke, "SUS: a \'quick and dirty\' usability scale," in Usability Evaluation in Industry, '
  + 'P. W. Jordan, B. Thomas, B. A. Weerdmeester, and I. L. McClelland, Eds. London, U.K.: Taylor '
  + '& Francis, 1996, pp. 189–194.',
  'A. Bangor, P. Kortum, and J. Miller, "Determining what individual SUS scores mean: adding an '
  + 'adjective rating scale," J. Usability Stud., vol. 4, no. 3, pp. 114–123, 2009.',
  'V. Venkatesh, M. G. Morris, G. B. Davis, and F. D. Davis, "User acceptance of information '
  + 'technology: toward a unified view," MIS Quart., vol. 27, no. 3, pp. 425–478, 2003.',
  'J. R. Lewis, "The System Usability Scale: past, present, and future," Int. J. '
  + 'Human–Computer Interaction, vol. 34, no. 7, pp. 577–590, 2018.',
  'J. Sauro and J. R. Lewis, Quantifying the User Experience: Practical Statistics for User '
  + 'Research, 2nd ed. Cambridge, MA, USA: Morgan Kaufmann, 2016.',
  'M. A. Abu Bakar, N. Jailani, Z. Shukur, and N. F. Mohd Yatim, "Final year supervision '
  + 'management system as a tool for monitoring computer science projects," Procedia Soc. Behav. '
  + 'Sci., vol. 18, pp. 273–281, 2011. ⟦verificar páginas y DOI⟧',
  'I. Romdhani, E. Tawse, and S. Habibullah, "Student project performance management system for '
  + 'effective final year and dissertation projects supervision," in Proc. London Int. Conf. '
  + 'Education, 2011. ⟦verificar⟧',
  'O. H. Kar, N. Fadzal et al., "Integrated supervision and evaluation system for final year '
  + 'project," in Proc. IEEE Student Conf. Research and Development, 2017. ⟦verificar⟧',
  '"Prototype development of a Final Year Project Management System to monitor student’s '
  + 'performance," J. Adv. Res. Appl. Sci. Eng. Technol., vol. 40, 2024. ⟦verificar autores, '
  + 'número y páginas⟧',
  'Salmi and Darmatasia, "Web-based thesis management and monitoring system," J. Agents, 2023. '
  + '⟦verificar⟧',
  '⟦PENDIENTE: [11]–[15], la bibliografía docente de §II-A.⟧',
];
refs.forEach((r, i) => add(new Paragraph({
  spacing: { line: 300, after: 80 }, alignment: AlignmentType.JUSTIFIED,
  indent: { left: 520, hanging: 520 },
  children: trozos(`[${i + 1}]\t${r}`, { size: 22 }),
})));

// --- el documento -----------------------------------------------------------
const doc = new Document({
  creator: 'Javier Gómez Pilar',
  title: 'Supervision Is a Relation, Not a Role',
  styles: {
    default: {
      document: { run: { font: 'Times New Roman', size: 24 } },
      heading1: { run: { font: 'Times New Roman', size: 24, bold: true },
                  paragraph: { spacing: { before: 360, after: 180 }, keepNext: true } },
      heading2: { run: { font: 'Times New Roman', size: 24, italics: true },
                  paragraph: { spacing: { before: 240, after: 120 }, keepNext: true } },
      heading3: { run: { font: 'Times New Roman', size: 24, italics: true },
                  paragraph: { spacing: { before: 180, after: 100 }, keepNext: true } },
    },
  },
  sections: [{
    properties: {
      page: {
        size: { width: 12240, height: 15840 },          // Letter
        margin: { top: 1440, right: 1440, bottom: 1440, left: 1440 },
      },
      // Numeracion de lineas: no la exige IEEE, pero a un revisor le ahorra
      // describir donde esta lo que comenta. Se quita borrando estas dos lineas.
      lineNumbers: { countBy: 1, restart: LineNumberRestartFormat.CONTINUOUS, distance: 360 },
    },
    children: cuerpo,
  }],
});

// NO MACHACAR EL TRABAJO DE NADIE. En cuanto Javier abra el .docx y escriba
// dentro, el fichero de Word es el bueno y este script ya solo sabe la primera
// version. Si el .docx es mas nuevo que este generador, es que lo han tocado a
// mano: se para y lo dice. Con --forzar se machaca, que para eso se pide.
const forzar = process.argv.includes('--forzar');
if (!forzar && fs.existsSync(SALIDA)
    && fs.statSync(SALIDA).mtimeMs > fs.statSync(__filename).mtimeMs) {
  console.error(
    `\n  ${path.basename(SALIDA)} es MAS NUEVO que este generador.\n`
    + '  Parece editado a mano, y regenerarlo borraria esos cambios.\n\n'
    + '  Si de verdad quieres rehacerlo desde cero:  node ' + path.relative(process.cwd(), __filename)
    + ' --forzar\n');
  process.exit(1);
}

Packer.toBuffer(doc).then((buf) => {
  fs.writeFileSync(SALIDA, buf);
  console.log(`${path.basename(SALIDA)}: ${(buf.length / 1024).toFixed(0)} KB`);
});
