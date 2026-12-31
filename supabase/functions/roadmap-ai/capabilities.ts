// Debe coincidir con src/shared/lib/roadmap/evidence.ts (lo comprueba evidence.test.ts).
// El código no prueba publicación en tiendas ni cobros reales.
export const capabilities = [
  { title: 'Rutinas personalizadas', evidence: 'Verificado en código · Editor semanal por grupos musculares' },
  { title: 'Seguimiento en sala', evidence: 'Verificado en código · Registro de series, repeticiones, carga y RPE' },
  { title: 'Sobrecarga progresiva', evidence: 'Verificado en código · Propone subir peso, añadir rep, mantener o repetir' },
  { title: 'Scan Corporal (V1)', evidence: 'Verificado en código · Foto opcional y estimación orientativa' },
  { title: 'Nutrición básica', evidence: 'Verificado en código · Calorías de mantenimiento y objetivo, proteína diaria' },
  { title: 'Sustitución inteligente', evidence: 'Verificado en código · Alternativas por músculo y disciplina' },
  { title: 'Dynamic Island & Lock Screen (Live Activities)', evidence: 'Verificado en código · Live Activity nativa del entreno, descanso, pausa y resumen' },
  { title: 'Objetivos de macronutrientes', evidence: 'Verificado en código · Proteína, carbohidratos y grasa según tus datos' },
  { title: 'Registro diario de comidas', evidence: 'Verificado en código · Marcas cada comida y el anillo del día se llena' },
  { title: 'Ajuste nutricional según objetivo', evidence: 'Verificado en código · Las calorías y los macros cambian con tu objetivo y tu escáner' },
  { title: 'Tarjeta de entrenamiento para compartir', evidence: 'Verificado en código · Resumen, récords, niveles, logros, músculos y volumen' },
  { title: 'Historial y estadísticas de entrenamiento', evidence: 'Verificado en código · Calendario, marcas y evolución de cada ejercicio' },
  { title: 'Entrenamiento en isla dinámica y bloqueo', evidence: 'Verificado en código · Live Activity del entreno y el descanso' },
  { title: 'Inicio rápido de rutinas', evidence: 'Verificado en código · El widget «Próximo entreno» lo empieza de un toque' },
  { title: 'Sincronización con Apple Health', evidence: 'Verificado en código · Cada entreno se guarda en Salud' },
  { title: 'Comunidad Autopilot', evidence: 'Verificado en código · Rutinas de la comunidad con autor y revisión' },
  { title: 'Retos y tablas de clasificación (Leaderboards)', evidence: 'Verificado en código · Retos propios y ranking semanal con amigos' },
  { title: 'Dashboard Web', evidence: 'Verificado en código · La app entera también en la web' },
];
export function evidenceFor(title: string) {
  return capabilities.find(c => c.title.toLocaleLowerCase('es').trim() === title.toLocaleLowerCase('es').trim())?.evidence ?? '';
}
