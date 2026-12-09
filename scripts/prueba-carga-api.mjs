// Prueba de carga: lanza N peticiones simultáneas repartidas entre varios
// endpoints de lectura de la API y mide tiempos de respuesta y errores.
//
// Solo hace lecturas (GET); no crea ni modifica datos.
//
// Uso (PowerShell, desde backend-repo):
//   $env:MINERVA_TOKEN = Read-Host 'Token'
//   node scripts/prueba-carga-api.mjs --grupo <grupoId> [--quiz <quizId>]
//        [--concurrencia 420] [--rondas 3] [--base http://127.0.0.1:8090]
//
// El token debe ser de un usuario con acceso al grupo (su docente, un
// director o un administrador). Se obtiene en el navegador, con la sesión
// iniciada: F12 > Consola > sessionStorage.getItem('token')

const args = Object.fromEntries(
  process.argv.slice(2).reduce((pares, valor, i, lista) => {
    if (valor.startsWith('--')) pares.push([valor.slice(2), lista[i + 1]]);
    return pares;
  }, []),
);

const base = (args.base || 'http://127.0.0.1:8090').replace(/\/$/, '');
const concurrencia = Number(args.concurrencia || 420);
const rondas = Number(args.rondas || 3);
const pausaMs = Number(args.pausa || 2000);
const grupo = args.grupo;
const quiz = args.quiz;
const token = (process.env.MINERVA_TOKEN || '').trim().replace(/^"|"$/g, '');

if (!grupo || !token) {
  console.error('Falta --grupo <grupoId> o la variable MINERVA_TOKEN.');
  process.exit(1);
}

const endpoints = [
  ['Grupo', `/api/grupos/${grupo}`],
  ['Alumnos del grupo', `/api/grupos/${grupo}/alumnos`],
  ['Currículo del grupo', `/api/grupos/${grupo}/curriculo`],
  ['Quizzes del grupo', `/api/quizzes?grupoId=${grupo}`],
];
if (quiz) {
  endpoints.push(['Quiz', `/api/quizzes/${quiz}`]);
  endpoints.push(['Preguntas del quiz', `/api/quizzes/${quiz}/preguntas`]);
}

async function peticion([nombre, ruta]) {
  const inicio = performance.now();
  try {
    const respuesta = await fetch(base + ruta, {
      headers: { Authorization: `Bearer ${token}` },
      signal: AbortSignal.timeout(60_000),
    });
    await respuesta.arrayBuffer();
    return { nombre, ms: performance.now() - inicio, estado: respuesta.status };
  } catch (error) {
    const estado = error.name === 'TimeoutError' ? 'timeout' : 'sin conexión';
    return { nombre, ms: performance.now() - inicio, estado };
  }
}

function percentil(ordenados, p) {
  if (ordenados.length === 0) return 0;
  return ordenados[Math.min(ordenados.length - 1, Math.ceil((p / 100) * ordenados.length) - 1)];
}

const fmt = (ms) => `${Math.round(ms)} ms`;

// Comprobación previa: una petición por endpoint, para no lanzar la carga
// con un token o un id que no funcionan.
for (const endpoint of endpoints) {
  const r = await peticion(endpoint);
  if (r.estado !== 200) {
    console.error(`${endpoint[0]} (${endpoint[1]}) respondió ${r.estado}. Revisa el token y los ids.`);
    process.exit(1);
  }
}

console.log(`${concurrencia} peticiones simultáneas × ${rondas} rondas contra ${base}`);
console.log(`Endpoints: ${endpoints.map(([n]) => n).join(', ')}\n`);

const todas = [];
for (let ronda = 1; ronda <= rondas; ronda++) {
  const inicio = performance.now();
  const resultados = await Promise.all(
    Array.from({ length: concurrencia }, (_, i) => peticion(endpoints[i % endpoints.length])),
  );
  const duracion = performance.now() - inicio;
  const fallidas = resultados.filter((r) => r.estado !== 200).length;
  todas.push(...resultados);
  console.log(
    `Ronda ${ronda}: ${fmt(duracion)} en total · ${Math.round(concurrencia / (duracion / 1000))} peticiones/s · ` +
      `${fallidas} con error`,
  );
  if (ronda < rondas) await new Promise((r) => setTimeout(r, pausaMs));
}

const filas = endpoints.map(([nombre]) => {
  const propias = todas.filter((r) => r.nombre === nombre);
  const ok = propias.filter((r) => r.estado === 200).map((r) => r.ms).sort((a, b) => a - b);
  const errores = {};
  for (const r of propias) if (r.estado !== 200) errores[r.estado] = (errores[r.estado] || 0) + 1;
  return {
    Endpoint: nombre,
    Peticiones: propias.length,
    OK: ok.length,
    'p50': fmt(percentil(ok, 50)),
    'p95': fmt(percentil(ok, 95)),
    'p99': fmt(percentil(ok, 99)),
    'Máximo': fmt(ok.at(-1) || 0),
    Errores: Object.entries(errores).map(([e, n]) => `${e}: ${n}`).join(', ') || '—',
  };
});
console.log('');
console.table(filas);

const ok = todas.filter((r) => r.estado === 200).map((r) => r.ms).sort((a, b) => a - b);
console.log(`Total: ${todas.length} peticiones · ${ok.length} correctas · ${todas.length - ok.length} con error`);
console.log(`Tiempo de respuesta general: p50 ${fmt(percentil(ok, 50))} · p95 ${fmt(percentil(ok, 95))} · máximo ${fmt(ok.at(-1) || 0)}`);
