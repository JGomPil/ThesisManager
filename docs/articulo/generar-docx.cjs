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

const TITULO = 'When the Work Actually Happens: The Rhythm of Final-Year Project '
             + 'Supervision, and the Limits of Satisfaction Questionnaires';

add(new Paragraph({
  alignment: AlignmentType.CENTER, spacing: { after: 240, line: 300 },
  children: [new TextRun({ text: TITULO, font: 'Times New Roman', size: 32, bold: true })],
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

// --- Resumen estructurado
add(h1('Abstract'));
add(p('⟦IEEE Transactions on Education exige resumen estructurado; comprobar los epígrafes exactos '
    + 'en la guía de autores vigente antes de enviar.⟧', { spacing: SENCILLO, sangria: false }));
[
  ['Contribution', 'When the submission date of a student project is fixed by the institution, '
    + 'what varies between projects is not how long they take but where in that time the work '
    + 'sits. This paper reports the first event-level description of that rhythm, measured '
    + 'project by project from the timestamps left by an instrumented supervision platform, and '
    + 'tests whether participants’ perception of the platform corresponds to it. It also '
    + 'documents, with data, why two outcome measures in routine use — the grade and the '
    + 'number of days of delay — are unusable in this setting.'],
  ['Background', 'Research groups supervise undergraduate final-year projects, master’s '
    + 'theses, and doctoral theses concurrently, and the same person is routinely a supervisor in '
    + 'one project and a student in another. Platforms for managing such projects assume global '
    + 'roles and are evaluated with acceptance questionnaires administered shortly after '
    + 'deployment; their effect on the process they manage is rarely measured at all.'],
  ['Research questions', 'RQ1: How is recorded supervision activity distributed over the life of '
    + 'a project, and does the distribution differ where the deadline is imposed by the '
    + 'institution and where it is not? RQ2: Does that rhythm distinguish projects defended in '
    + 'the ordinary examination call from those defended in the resit call or not defended? RQ3: '
    + 'How do students and supervisors rate usability and perceived usefulness, and do the roles '
    + 'differ? RQ4 (primary): Do perception and process agree within the same projects?'],
  ['Methodology', 'Observational cohort study in one research group over three academic years. '
    + 'For every project, each recorded trace — a completed task, a submitted version, a '
    + 'comment — is placed in the life of the project as a fraction between 0 and 1, and '
    + 'their mean is the centre of gravity of the work. Perception is measured at project closure '
    + 'with the System Usability Scale and five usefulness items derived from UTAUT. Five '
    + 'hypotheses and the complete analysis plan, including the inclusion rule and what would '
    + 'falsify the primary hypothesis, were fixed and published in a public repository before the '
    + 'first response existed.'],
  ['Findings', '⟦R1: tres o cuatro frases, una por pregunta, escritas al final⟧'],
].forEach(([k, v]) => add(new Paragraph({
  spacing: { line: 300, after: 120 }, alignment: AlignmentType.JUSTIFIED,
  children: [new TextRun({ text: `${k}—`, font: 'Times New Roman', size: 22, italics: true }),
             ...trozos(v, { size: 22 })],
})));
add(new Paragraph({
  spacing: { line: 300, after: 240 }, alignment: AlignmentType.JUSTIFIED,
  children: [new TextRun({ text: 'Index Terms—', font: 'Times New Roman', size: 22, italics: true }),
             new TextRun({ text: 'Academic procrastination, academic supervision, capstone '
               + 'projects, doctoral education, educational technology, final year projects, '
               + 'learning analytics, usability.', font: 'Times New Roman', size: 22 })],
}));

// --- I. INTRODUCTION
add(h1('I. Introduction'));
add(p('Supervising academic projects is teaching work for which nobody is allocated time. In a '
  + 'single term one supervisor in an experimental research group may carry four undergraduate '
  + 'projects due in June, two master’s theses with a deposit date, and a doctoral candidate '
  + 'in her third year. The state of each lives in a mixture of email threads, a shared '
  + 'spreadsheet, and memory.', { sangria: false }));
add(p('Every supervisor believes they know how this goes: nothing happens for months, and then '
  + 'everything happens at once. Nobody has measured it. The reason is not lack of interest but '
  + 'lack of a record: a system that stores the current state of each project answers "where are '
  + 'we now" and destroys the answer to "how did we get here" every time it is updated. The '
  + 'moment at which something happened cannot be recovered afterwards — either it was '
  + 'written down as it happened, or it is gone — and conventional academic management '
  + 'systems do not write it down.'));
add(p('A second problem is specific to research groups and shaped the design of the platform '
  + 'reported here. Academic relationships there are neither mutually exclusive nor global: a '
  + 'postdoctoral researcher co-supervises a master’s thesis while finishing her own '
  + 'doctorate; a doctoral candidate tutors an undergraduate project. Software that treats "role" '
  + 'as a property of a person must then either grant that person the union of all privileges '
  + '— so the doctoral candidate can read supervision notes written about her peers — '
  + 'or require two accounts for one human being. Both are observed in practice, and both are the '
  + 'same modeling error.'));

add(h2('A. Two measures that do not work here, and why that matters'));
add(p('Studies of educational tools routinely use two outcome measures: the grade, and some '
  + 'measure of delay. In the setting studied here neither can be used, and the reasons are worth '
  + 'stating because they are not peculiar to this group.', { sangria: false }));
add(p('The grade does not vary. In this degree almost every final-year project is awarded the top '
  + 'mark ⟦R2: la distribución exacta, que se informa en §V-B⟧. A variable with a degenerate '
  + 'distribution cannot measure the effectiveness of anything: it produces a confident "no '
  + 'significant difference" that means only that there was nothing to differ. The grade is '
  + 'reported here as a descriptive result and used in no test.'));
add(p('Delay, measured in days, does not vary either, because the submission date is not the '
  + 'student’s to choose: it is set by the examination calendar. Delay in this setting is '
  + 'not continuous but categorical — a project is defended in the ordinary call, in the '
  + 'resit call, or not at all — and that is how it is measured here.'));
add(p('What does vary, and varies a great deal, is **when the work happens inside the fixed '
  + 'window**. That is the object of this study.'));

add(h2('B. Contribution'));
add(p('This paper makes four contributions.', { sangria: false }));
add(lista([
  '1)\tAn event-level description of the rhythm of supervised project work: for each project, '
  + 'where in its life the recorded work sits. To the author’s knowledge this has not been '
  + 'reported before, because it requires a record that timestamps events as they happen rather '
  + 'than storing the current state.',
  '2)\tA test of whether that rhythm distinguishes projects that are defended in the ordinary '
  + 'examination call from those that are not — that is, whether a signal observable in '
  + 'January says anything about an outcome decided in June.',
  '3)\tA test of whether what participants say about the platform corresponds to what the record '
  + 'shows about their projects. This is rarely possible: whoever administers the questionnaire '
  + 'seldom holds the process data, and whoever holds the process data seldom administers a '
  + 'questionnaire.',
  '4)\tA design principle, with its justification: authorization that follows the relation '
  + 'between a person and a project rather than a global role, together with a demonstration that '
  + 'recording the process costs almost nothing on the day it is decided and cannot be decided '
  + 'retroactively.',
]));
add(p('The platform is open source under the MIT license, deployable at zero marginal cost, and '
  + 'archived with a persistent identifier ⟦DOI de Zenodo⟧, so that what is described here can be '
  + 'reused rather than merely read.'));

add(h2('C. Research questions and hypotheses'));
add(p('RQ1 (the rhythm). How is recorded supervision activity distributed over the life of a '
  + 'project, and is the distribution different where the deadline is imposed by the institution '
  + 'and where there is none?', { sangria: false }));
add(p('RQ2 (the outcome that exists here). Does the rhythm distinguish projects defended in the '
  + 'ordinary call from those defended in the resit call or not defended?'));
add(p('RQ3 (perception). How do students and supervisors rate usability and perceived usefulness, '
  + 'and do the two roles differ?'));
add(p('RQ4 (the bridge, and the primary question). Do perception and process agree?'));
add(p('RQ4 is the question the study exists for. A negative answer would be the more consequential '
  + 'one: it would mean that a satisfaction questionnaire — the instrument with which most '
  + 'educational tools are evaluated — can report success while the process it was meant to '
  + 'improve is unchanged. For that reason the prediction is stated in the negative and in '
  + 'advance: predicting a dissociation before seeing the data is what makes the result worth '
  + 'anything, whereas finding one afterwards and presenting it as a discovery would be the '
  + 'reporting of a coincidence.'));
add(p('Table I states the five hypotheses with the test that decides each, as they were published '
  + 'before any data existed.'));
add(tabla('I', 'Hypotheses and pre-specified tests',
  ['', 'Prediction', 'Test', 'Effect size'],
  [
    ['H1', 'The centre of gravity of the recorded work is above 0.50, i.e. work accumulates in the '
      + 'second half of the available time', 'One-sample Wilcoxon against 0.50',
      'r; median with CI'],
    ['H1b', 'Exploratory: the concentration is stronger where the deadline is imposed '
      + '(undergraduate, master’s) than where there is none (doctoral)',
      'Mann–Whitney between deadline regimes', 'r with CI'],
    ['H2', 'Projects defended in the ordinary call have an earlier centre of gravity than those '
      + 'defended in the resit call or not defended',
      'Kruskal–Wallis across the three groups; pairwise with Holm',
      'ε²; r per pair'],
    ['H3', 'Mean SUS is at or above the published benchmark of 68',
      'One-sample test against 68', 'd; 95% CI of the mean'],
    ['H4', 'Supervisors report higher perceived usefulness than students',
      'Mann–Whitney; then item by item with Holm', 'r'],
    ['H5', 'PRIMARY. Perceived usefulness and the centre of gravity do NOT reach a moderate '
      + 'association (|ρ| < 0.30). Pre-specified reading: if the CI excludes ρ = 0.50, '
      + 'satisfaction does not substitute for process measurement; if a moderate association '
      + 'appears, H5 is falsified and the paper says so',
      'Spearman at project level with bootstrap CI; perceived usefulness by examination call',
      'ρ; counts in the four quadrants of Fig. 5'],
  ],
  [700, 3900, 2900, 1700]));

// --- II. BACKGROUND
add(h1('II. Background'));
add(h2('A. When students work, and why it is hard to know'));
add(p('⟦PENDIENTE: dos o tres párrafos con 4–6 referencias, y ahora la búsqueda es fácil porque '
  + 'hay literatura abundante. Qué buscar: (a) procrastinación académica y su relación con el '
  + 'rendimiento (Steel 2007 es la revisión canónica; Kim & Seo 2015 el metaanálisis); (b) '
  + 'estudios con datos de registro —learning analytics— sobre CUÁNDO se trabaja: entregas en '
  + 'aulas virtuales, patrones de última hora; (c) la crítica de que esos estudios se hacen casi '
  + 'siempre sobre tareas semanales de una asignatura y no sobre un trabajo largo con una sola '
  + 'entrega. El hueco que hay que dejar señalado: de los TFG y las tesis, que duran un curso o '
  + 'tres años, no hay datos de ritmo porque no hay registro.⟧', { sangria: false }));
add(h2('B. Platforms for managing student projects'));
add(p('Systems for managing final-year projects and theses have been described repeatedly over '
  + 'the last fifteen years [6]–[10]. They converge on a common shape: an institutional '
  + 'deployment, and an authorization model based on global roles — typically student, '
  + 'supervisor, panel member, and administrator — each with a fixed set of functions. '
  + 'Their reported evaluations concentrate on acceptance and perceived usefulness of a prototype '
  + 'shortly after deployment, and the published descriptions do not address the case of one '
  + 'person holding several of those roles at once.', { sangria: false }));
add(p('Two further gaps matter here. Replication cost is rarely discussed, although it is the '
  + 'actual adoption barrier for a group without funding or technical support. And these systems '
  + 'are evaluated as systems — is it usable, is it accepted — rather than as '
  + 'instruments that could say something about the process they manage. The present study is '
  + 'designed around that second gap.'));
add(h2('C. Measuring usability and perceived usefulness'));
add(p('The System Usability Scale (SUS) [1] is a ten-item questionnaire with alternating '
  + 'polarity, scored from 0 to 100, whose interpretation is supported by large normative '
  + 'samples: a mean of 68 is the conventional reference point, and adjective anchors have been '
  + 'derived empirically [2]. Its psychometric behavior has been reviewed extensively [4], [5]. '
  + 'Perceived usefulness is measured with five items adapted from the Unified Theory of '
  + 'Acceptance and Use of Technology [3], worded separately for each role, because what a '
  + 'supervisor and a student find useful in a supervision platform is not the same thing.',
  { sangria: false }));

// --- III. THE INTERVENTION
add(h1('III. The platform, and the three decisions that made the study possible'));
add(h2('A. Authorization follows the relation, not the person'));
add(p('There is no global role in the platform. Participation is a record relating a person, a '
  + 'project, and an academic function, with its own start and end dates, and every authorization '
  + 'question is asked of that relation. A person’s capabilities in a project are the union '
  + 'of her active functions in that project, with per-record exceptions.', { sangria: false }));
add(p('The content of the decision is easiest to see in an example (Fig. 1). Suppose M. '
  + 'supervises undergraduate project P1, co-supervises master’s thesis P2, and is the '
  + 'doctoral candidate of thesis P3. In P1 she may edit the plan, record meetings, and read '
  + 'private supervision notes. In P2 the same, unless the principal supervisor restricted her. '
  + 'In P3 she may write her own tasks, convene meetings, and write the academic content of her '
  + 'own thesis — and she may not alter its status, its official dates, or her '
  + 'supervisors’ judgment of her progress, nor read anything belonging to anyone else in P1 '
  + 'or P2. None of this is a special case: it is the same rules applied to different records.'));
add(figura('figura-1-permisos.png', 742,
  'Fig. 1. Authorization follows the relation. The same account holds three academic functions at '
  + 'once, and each resolves to a different set of capabilities: a co-supervisor differs from the '
  + 'principal supervisor in exactly one of them, and the student has genuine write access to her '
  + 'own planning and to the academic content of her thesis, and none to its official record.'));
add(p('Three consequences make this worth reporting rather than a schema detail. A change of '
  + 'supervisor is recorded rather than overwritten, because participation has dates. A person '
  + 'who leaves the group loses access to the projects she left and keeps the record of having '
  + 'been in them, which is what supervision requires and what a global role expresses badly. And '
  + 'the model degrades honestly: someone with no participation in a project sees nothing, with '
  + 'no special-case code to audit.'));

add(h2('B. What is promised is what is enforced'));
add(p('A platform that tells a student "your supervisor cannot see this" makes a claim the '
  + 'student cannot verify. The design treats such claims as testable propositions, which matters '
  + 'to this study and not only to the engineering: Section IV asks participants to rate a tool '
  + 'whose privacy behavior they were told about, and if those statements were not true the '
  + 'measurement would be of something else.', { sangria: false }));
add(p('All application code is public and runs in the user’s browser with a public key, so '
  + 'no authorization decision can be taken there: hiding a control is usability, never '
  + 'protection. Every access rule is a row-level security policy in the database, and the '
  + 'repository contains 244 labeled assertions, executed against a disposable database on every '
  + 'deployment, each of which assumes an identity and then asserts what that person can and '
  + 'cannot read or write. A live installation can be checked with one query returning 32 '
  + 'pass/fail rows. The one deliberate asymmetry in the system illustrates the approach: a '
  + 'supervisor can see when each of her active students last used the platform, an administrator '
  + 'can see this for anyone, and a student cannot see it for her supervisor.'));

add(h2('C. The process is recorded as it happens'));
add(p('This is the decision that made the present study possible, and the only one of the three '
  + 'that could not have been taken later (Fig. 2). A conventional schema stores current state, '
  + 'so moving a date erases the previous one and completing a task leaves no trace of when. Here '
  + 'every change of state and every artifact carries a timestamp written as it happens: tasks '
  + 'with their completion time, document versions with their submission and review times, '
  + 'comments with their creation time, and a separate history record for every change of status '
  + 'or date. A missing column can be added and populated tomorrow; a time series that was never '
  + 'written cannot be reconstructed, not even from a backup.', { sangria: false }));
add(figura('figura-2-registro.png', 470,
  'Fig. 2. The life of a project and what is recorded at each step. The top row is common to any '
  + 'supervision platform; the bottom row is what makes it possible to ask, years later, whether '
  + 'the platform helped — and it only works if it was switched on from the beginning.'));
add(p('Two further decisions belong to the same design. How a project ended is a closed list of '
  + 'eight reasons rather than free text, which yields four unmatchable spellings of "dropped '
  + 'out". And the end-of-project questionnaire (Section IV-D) is triggered by the project '
  + 'reaching a terminal state rather than by a calendar date, so that every project is asked at '
  + 'the same point in its own life rather than at the same point in the researcher’s.'));

add(h2('D. What the platform does, and what it costs'));
add(p('Briefly, since it is not the contribution: configurable project types carrying their own '
  + 'rules and task templates; participation with any number of supervisors, co-supervisors, '
  + 'students, and collaborators; planning with tasks, dependencies, milestones, a board, and a '
  + 'timeline; meetings with attendance, minutes, and agreements; private supervision notes in a '
  + 'separate table with its own policy; deliverables with versions, review dates, and threaded '
  + 'comments; notifications; and two separate progress figures — the supervisor’s '
  + 'academic judgment and the mechanical percentage of completed tasks — the second of '
  + 'which is never presented as the first.', { sangria: false }));
add(p('The platform is a single-page application served as static files, talking to a managed '
  + 'PostgreSQL database over a generated interface. There is no application server to patch, '
  + 'scale, or pay for: a group clones the repository, creates a free database project, pastes '
  + 'one installation script, sets two public values, and enables static hosting. The marginal '
  + 'cost of the deployment reported here has been zero since November 2026. For an evaluation '
  + 'this is not a footnote: it determines who could adopt the intervention if it works.'));

// --- IV. METHOD
add(h1('IV. Method'));
add(h2('A. Design'));
add(p('Observational cohort study in one research group over three academic years. It is not a '
  + 'trial: randomly assigning students to supervision with or without the platform is both '
  + 'impracticable and ethically questionable, and this paper says so rather than implying an '
  + 'experiment. The analyses are within-cohort throughout, which avoids the recall problem that '
  + 'a comparison with earlier cohorts would face — for projects supervised before the '
  + 'platform there is, by construction, no record of when anything happened.', { sangria: false }));
add(p('The unit of analysis is the project for RQ1, RQ2, and RQ4, and the person for RQ3, since '
  + 'a project with two students yields two responses. Inclusion: projects of the undergraduate, '
  + 'master’s, and doctoral types belonging to the group, started within the study period, '
  + 'in a terminal state at the data cutoff, and not deleted. Exclusions fixed in advance: '
  + 'internal-student academy projects, which follow a different arrangement, and demonstration '
  + 'projects. Data cutoff: 30 September 2029, so that a full academic year is included.'));
add(p('One further inclusion rule was fixed in advance and governs RQ1, RQ2, and RQ4: a project '
  + 'enters those analyses only if it has at least five timestamped traces. Below that, a centre '
  + 'of gravity is an accident of one or two events. Projects excluded by this rule are counted '
  + 'and described separately, never dropped silently, and the proportion they represent is '
  + 'itself reported as a result, since it measures how completely the process was recorded.'));
add(figura('figura-3-diseno.png', 720,
  'Fig. 3. Study design and flow of projects. Boxes with a dashed outline are filled at the data '
  + 'cutoff. Exclusions leave the cohort rather than passing through it, and every box is '
  + 'counted. The timeline shows the sequence that makes pre-specification verifiable: the '
  + 'protocol was published before the first questionnaire response existed.'));

add(h2('B. Context and participants'));
add(p('One biomedical engineering research group at a Spanish public university, supervising '
  + 'undergraduate final-year projects, master’s theses, and doctoral theses. The platform '
  + 'has been the group’s record of supervision since November 2026; it was not introduced '
  + 'for the purpose of this study, and taking part in the study is not a condition of using it. '
  + '⟦R3: número de personas y de trabajos por tipo y curso (Tabla III).⟧', { sangria: false }));

add(h2('C. The rhythm, and how it is measured'));
add(p('For each project, every recorded trace is placed in the life of the project as a fraction '
  + 'between 0 (the start date) and 1 (the closure date). The centre of gravity is the mean of '
  + 'those fractions: 0.5 means the work was spread evenly, and a higher value means it '
  + 'accumulated towards the end. Fig. 4 shows the measure and the two hypotheses that rest on '
  + 'it.', { sangria: false }));
add(figura('figura-4-trayectoria.png', 660,
  'Fig. 4. When the work happens, and how it is measured. Schematic. The diagonal is the '
  + 'reference an evenly spread project would follow; the further a curve bows below it, the more '
  + 'the work accumulated at the end. The two curves shown are the two deadline regimes compared '
  + 'in H1b.'));
add(p('Three classes of trace are counted, and only three: completed tasks, submitted document '
  + 'versions, and comments. Each is written by the platform as the event happens and none can be '
  + 'back-dated by a user. Meetings are deliberately excluded. They are recorded in this group '
  + 'only occasionally, and a variable collected half of the time is worse than one not collected '
  + 'at all, because it looks like data; the decision was taken before any analysis, on the '
  + 'grounds of coverage rather than of result.'));
add(p('Two descriptive variables accompany the centre of gravity. The share of traces in the '
  + 'final quarter of the project shows the shape without depending on a single number. The '
  + 'initial silence — the position of the very first trace — measures how long a '
  + 'project runs before anything at all is recorded.'));
add(p('What the measure is not should be stated plainly, because it bounds every conclusion '
  + 'drawn from it. It is a measure of recorded activity, not of effort. A student who spends '
  + 'three weeks writing without touching the platform does not appear in it. What is being '
  + 'measured is the rhythm at which the work becomes visible within the supervision '
  + 'relationship, which is the pertinent construct for a supervision platform, but it is not '
  + 'time on task and is not presented as such. Relatedly, the platform does not record sessions: '
  + 'it keeps one timestamp per person, the most recent access, with no history, a privacy '
  + 'decision taken before this study was conceived and not reversed for it, since recording more '
  + 'would let a supervisor reconstruct a doctoral candidate’s working hours.'));
add(tabla('II', 'Variables and their provenance',
  ['Variable', 'Source', 'Note'],
  [
    ['Centre of gravity †', 'Mean position of every timestamped trace',
      'The variable of H1. Position = (trace date − start) / (closure − start)'],
    ['Share in the final quarter †', 'Traces with position above 0.75',
      'Descriptive; shows the shape without resting on one number'],
    ['Initial silence †', 'Position of the first trace',
      'How long the project runs before anything is recorded'],
    ['Number of traces', 'Count',
      'Inclusion rule: at least five. The proportion excluded is itself reported'],
    ['Deadline regime', 'Project type',
      'Imposed (undergraduate, master’s) against none (doctoral). The variable of H1b'],
    ['Examination call', 'Defence or closure date against the academic calendar',
      'Ordinary, resit, or not defended. This is the form delay takes when the date is fixed'],
    ['Outcome', 'Closure reason, a closed list of eight values',
      'Grouped into three, decided in advance: completed, not completed, continued elsewhere'],
    ['Grade', 'Participation record',
      'REPORTED, NOT TESTED. Degenerate in this degree; see Sections I-A and V-B'],
    ['SUS (0–100)', 'Ten raw items',
      'Stored raw; the sign correction of negatively worded items is applied when scoring, never '
      + 'when storing'],
    ['Perceived usefulness', 'Five items, 1–5',
      'Reported item by item and as a mean; the mean alone hides that two items may move in '
      + 'opposite directions'],
    ['Role', 'Respondent role',
      'Student or supervisor; the usefulness items are worded differently for each, deliberately'],
    ['Response rate', 'Eligible against answered', 'Reported always, overall and by outcome'],
  ],
  [2300, 3000, 3900]));
add(p('Variables marked with a dagger could not be computed from a conventional record: they '
  + 'exist only because every trace was timestamped as it was created.', { spacing: SENCILLO }));

add(h2('D. Instruments'));
add(p('When a project reaches a terminal state, its student and its supervisors are each invited, '
  + 'through the platform itself, to answer the Spanish version of the ten-item SUS [1], five '
  + 'usefulness items derived from UTAUT [3] and worded for their role, and one open question. '
  + 'The invitation is addressed to the participant and not to the project: a project with two '
  + 'students produces two independent invitations.', { sangria: false }));
add(p('Three properties of the instrument as deployed bear on validity. Responses are stored raw. '
  + 'They are write-once: the table has no update or delete policy for anyone, including '
  + 'administrators, so a response cannot be revised after the fact, by the respondent or by the '
  + 'researcher. And a supervisor cannot see her student’s response, nor whether she '
  + 'answered; only aggregate figures reach the group administrator, through a function that '
  + 'returns counts and never rows. The questionnaire is offered after the grade has been set, '
  + 'which removes the most obvious incentive to answer favorably, though not social desirability '
  + 'in general.'));

add(h2('E. Pre-specification'));
add(p('The protocol — research questions, hypotheses, variables, inclusion rule, analysis '
  + 'plan, and consent text — was fixed on 15 December 2026, before the first questionnaire '
  + 'response existed, and published in the project’s public repository. The protocol and '
  + 'the database change that creates the response table are adjacent commits in a public '
  + 'history, so the sequence is verifiable rather than asserted. Changes to the protocol are '
  + 'recorded in that document with their date and reason; the three that preceded data '
  + 'collection are listed there, and all three removed hypotheses that rested on variables '
  + 'without variance in this setting. ⟦R4: enumerar aquí los cambios posteriores al inicio de la '
  + 'recogida, si los hubo, o decir que no hubo ninguno.⟧', { sangria: false }));

add(h2('F. Analysis plan'));
add(p('The tests are those of Table I, in that order, and nothing else; any additional analysis '
  + 'is labeled exploratory in Section V. Five decisions were taken in advance so that they could '
  + 'not be taken later. Tests are non-parametric from the outset, since inspecting a '
  + 'distribution in order to choose a test is choosing the test by its result. Coverage is '
  + 'reported before anything else: if fewer than 70% of projects meet the five-trace rule, RQ1 '
  + 'and RQ2 become exploratory in their entirety, because a measure of rhythm computed on half '
  + 'the sample describes that half. For H5, responses from the same project are averaged, and '
  + 'the analysis is repeated separately by role as a sensitivity check, with both versions '
  + 'reported. Multiple comparisons are corrected with Holm within each family and not across '
  + 'families. Nothing is imputed: the number missing is reported for every variable, as is the '
  + 'response rate by outcome, which is where the bias of non-responding dropouts would appear. '
  + 'Cronbach alpha is reported for both scales.', { sangria: false }));

add(h2('G. Ethics and data protection'));
add(p('The study was submitted to the Research Ethics Committee of the University of Valladolid '
  + '⟦PENDIENTE: número y fecha de la aprobación⟧. Routine supervision data are collected under '
  + 'the institution’s public-interest mission; what required approval is the change of '
  + 'purpose to research. Consent for the questionnaire is recorded in a column constrained so '
  + 'that a response without consent cannot exist. No published query returns names or project '
  + 'titles — a title identifies the topic and, with it, the person — and no cell with '
  + 'fewer than five people is reported.', { sangria: false }));

// --- V. RESULTS
add(h1('V. Results'));
add(p('⟦Esta sección se rellena con los datos cerrados a 30-9-2029. Cada hueco dice de dónde '
  + 'sale; las consultas están en docs/EXPORTACION.md y se ejecutan contra el esquema en cada '
  + 'despliegue, así que no se habrán podrido.⟧', { sangria: false }));
add(h2('A. Sample and coverage'));
add(p('⟦R5: trabajos incluidos por tipo y curso; cuántos superan la regla de los cinco rastros y '
  + 'cuántos no, que es LO PRIMERO que hay que informar; respuestas por papel; tasa de respuesta '
  + 'global y por desenlace. Si la cobertura baja del 70 %, decir aquí que RQ1 y RQ2 pasan a '
  + 'exploratorias, tal como se preespecificó.⟧', { sangria: false }));
add(tabla('III', 'Characteristics of the included projects',
  ['', 'Undergraduate', 'Master’s', 'Doctoral', 'All'],
  [
    ['Projects closed in the period', '—', '—', '—', '—'],
    ['Meeting the five-trace rule, n (%)', '', '', '', ''],
    ['Traces per project, median (IQR)', '', '', '', ''],
    ['Duration, months, median (IQR)', '', '', '', ''],
    ['Defended in the ordinary call, n (%)', '', '', '', ''],
    ['Defended in the resit call, n (%)', '', '', '', ''],
    ['Not defended, n (%)', '', '', '', ''],
  ],
  [3400, 1450, 1450, 1450, 1450]));
add(h2('B. The grade does not vary'));
add(p('⟦R6: la distribución de la calificación, con su recuento. Es un resultado y no una '
  + 'disculpa: si el 90 % son dieces, decirlo con el número delante. Dos frases bastan, y la '
  + 'discusión se ocupa de lo que eso significa para los estudios que usan la nota como medida '
  + 'de eficacia.⟧', { sangria: false }));
add(h2('C. RQ1: when the work happens'));
add(p('⟦R7: el centro de gravedad (mediana, RIC, IC) y el contraste de H1 contra 0,50; la '
  + 'fracción del último cuarto; el silencio inicial; y la comparación entre regímenes de plazo '
  + '(H1b), con su intervalo y la etiqueta de exploratoria. La figura 4 se sustituye aquí por la '
  + 'versión con datos: una curva por trabajo, en gris, y la mediana encima.⟧', { sangria: false }));
add(h2('D. RQ2: does the rhythm distinguish the examination call?'));
add(p('⟦R8: centro de gravedad por convocatoria (ordinaria / extraordinaria / no defendió), '
  + 'Kruskal–Wallis, ε² y los pares con Holm. Si sale, enunciarlo en la forma en que un director '
  + 'lo pueda usar: a partir de qué valor, y en qué momento del curso se puede mirar.⟧',
  { sangria: false }));
add(tabla('IV', 'Rhythm by examination call',
  ['', 'Ordinary call', 'Resit call', 'Not defended', 'p'],
  [
    ['n projects', '', '', '', '—'],
    ['Centre of gravity, median (IQR)', '', '', '', ''],
    ['Share in the final quarter, %', '', '', '', ''],
    ['Initial silence, median', '', '', '', ''],
  ],
  [3400, 1600, 1500, 1500, 1200]));
add(h2('E. RQ3: usability and perceived usefulness'));
add(p('⟦R9: SUS medio con IC del 95 % y el contraste contra 68 (H3); el adjetivo del baremo; SUS '
  + 'y utilidad por papel (H4); los cinco ítems uno a uno con Holm; alfa de Cronbach de las dos '
  + 'escalas.⟧', { sangria: false }));
add(tabla('V', 'Usability and perceived usefulness, by role',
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
add(h2('F. RQ4: do perception and process agree?'));
add(p('⟦R10: Spearman entre utilidad percibida y centro de gravedad, a nivel de trabajo, con IC '
  + 'bootstrap; la misma correlación por papel como sensibilidad; la utilidad percibida por '
  + 'convocatoria; y el recuento de los cuatro cuadrantes. Decir explícitamente si H5 se sostiene '
  + 'o queda falsada, con esas palabras.⟧', { sangria: false }));
add(figura('figura-5-puente.png', 680,
  'Fig. 5. The primary analysis. One point per project; the shape of the marker is the '
  + 'examination call. The two discordant quadrants are the point of the study: a tool can be '
  + 'liked and change nothing, or be resented and still help.'));
add(h2('G. Open responses'));
add(p('⟦R11: categorías temáticas con su recuento y dos o tres citas por categoría, traducidas y '
  + 'sin nada que identifique a nadie.⟧', { sangria: false }));

// --- VI. DISCUSSION
add(h1('VI. Discussion'));
add(p('⟦R12: se escribe con los resultados delante. Lo que queda fijado ahora es qué significará '
  + 'cada desenlace posible, para no racionalizarlo después:⟧', { sangria: false }));
add(lista([
  '•\t⟦Si H1 se sostiene y H2 también⟧: hay una señal observable a mitad de curso sobre algo '
  + 'que se decide en junio. Enunciarla en la forma en que un director la pueda usar, y con sus '
  + 'falsos positivos delante, no escondidos.',
  '•\t⟦Si H1 se sostiene y H2 no⟧: el apelotonamiento es universal y no distingue a quien '
  + 'llega de quien no. Es un buen resultado y hay que decirlo sin disculparse: desmonta la idea '
  + 'de que trabajar al final es por sí solo el problema.',
  '•\t⟦Si H1 NO se sostiene⟧ — el trabajo está repartido —, es el resultado más '
  + 'llamativo del artículo, porque contradice una creencia universal del profesorado, y habrá '
  + 'que mirar con cuidado si es la medida la que falla (cobertura, trabajos cortos).',
  '•\t⟦Si RQ3 es alta y H5 se sostiene⟧: el resultado incómodo y el más importante. La '
  + 'herramienta gusta y no se corresponde con nada de lo que pasó. Es un argumento contra '
  + 'evaluar herramientas docentes solo con cuestionarios, y se dice sin suavizarlo.',
  '•\t⟦Si H5 queda falsada⟧: decirlo con esas palabras, y dedicar la discusión a la '
  + 'dirección de la causalidad, que este diseño no puede establecer.',
]));
add(h2('A. On the two measures that did not work'));
add(p('⟦R13: un párrafo, y merece la pena escribirlo bien, porque es la parte del artículo que '
  + 'sirve a quien no vaya a usar esta plataforma nunca. La idea: la calificación y los días de '
  + 'retraso son las dos medidas de resultado que usa por defecto la literatura de herramientas '
  + 'docentes, y en este contexto las dos son inservibles —una porque no varía, la otra porque no '
  + 'la decide el estudiante—. Comprobar que la variable de resultado tiene varianza antes de '
  + 'diseñar el estudio es barato; descubrirlo al analizar, no.⟧', { sangria: false }));
add(h2('B. Limitations and threats to validity'));
add(lista([
  '1)\tRecorded activity is not work. A student writing for three weeks without touching the '
  + 'platform does not appear in the measure. What is measured is the rhythm at which work '
  + 'becomes visible within the supervision relationship.',
  '2)\tThe researcher is an interested party, supervises many of the projects, and administers '
  + 'the group. This is the most serious threat and has no technical fix. Four mitigations are in '
  + 'place and verifiable: the instrument is published rather than homemade; the questionnaire is '
  + 'answered after the grade is set; responses cannot be edited or deleted by anyone, including '
  + 'the researcher; and the hypotheses and analysis plan were published before any data existed.',
  '3)\tUneven coverage of traces. Meetings were excluded for being logged only occasionally; if '
  + 'tasks, submissions, and comments also prove sparse for part of the sample, the centre of '
  + 'gravity of those projects is an accident. Hence the five-trace rule and the reported '
  + 'coverage.',
  '4)\tNo comparison group. There is no pre-platform cohort to compare against, because for '
  + 'projects supervised before the platform no record of timing exists — which is the '
  + 'premise of the paper rather than an oversight. The analyses are descriptive and '
  + 'associational throughout, in those words.',
  '5)\tSelf-selection of supervisors. Those who adopt a tracking platform were probably already '
  + 'supervising more methodically; part of any favorable pattern belongs to the supervisor. '
  + 'Adjusted for by supervisor if the sample allows.',
  '6)\tSocial desirability. Respondents are supervised by the person who administers the group. '
  + 'Mitigated in part — items ask about the system and not about people, the grade is '
  + 'already set, supervisors see nothing — but not eliminated.',
  '7)\tMissing data are not missing at random: the person who abandons a project is precisely the '
  + 'person who does not answer. The response rate is reported by outcome and not only overall.',
  '8)\tA single group, so external validity is limited by design. What transfers is not an effect '
  + 'size but the instrument and the method, both public and deployable at no cost.',
]));

// --- VII. CONCLUSION
add(h1('VII. Conclusion'));
add(p('⟦R14: tres párrafos, al final. El primero responde a las cuatro preguntas en una frase '
  + 'cada una. El segundo defiende lo que queda en pie salgan como salgan los resultados: que el '
  + 'ritmo de un trabajo dirigido se puede medir, que hasta ahora no se medía porque no se '
  + 'registraba, y que registrarlo cuesta poco el día que se decide y no se puede decidir '
  + 'después. El tercero, lo que haría falta a continuación: más grupos, con una herramienta que '
  + 'ya está disponible y es gratuita, y la pregunta que este diseño no puede contestar: si '
  + 'enseñarle a alguien su propio ritmo cambia su ritmo.⟧', { sangria: false }));

add(h1('Acknowledgment'));
add(p('⟦PENDIENTE: financiación del grupo si procede, y las personas que probaron la '
  + 'plataforma.⟧', { sangria: false }));

add(h1('References'));
[
  'J. Brooke, "SUS: a \'quick and dirty\' usability scale," in Usability Evaluation in Industry, '
  + 'P. W. Jordan, B. Thomas, B. A. Weerdmeester, and I. L. McClelland, Eds. London, U.K.: '
  + 'Taylor & Francis, 1996, pp. 189–194.',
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
  '⟦PENDIENTE: [11]–[16], la bibliografía de §II-A: procrastinación académica y datos de '
  + 'registro sobre cuándo se trabaja.⟧',
].forEach((r, i) => add(new Paragraph({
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
