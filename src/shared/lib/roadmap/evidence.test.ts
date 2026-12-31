import { existsSync, readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { broughtForward, codeEvidence, neverPlanned, reconcile, evidenceLabel } from '@/shared/lib/roadmap/evidence';
import { capabilities } from '../../../../supabase/functions/roadmap-ai/capabilities';

describe('Evidencia del Roadmap', () => {
  it.each(codeEvidence.flatMap(e => [...e.files, ...e.tests].map(f => [e.title, f])))('%s: existe %s', (_t, file) => {
    expect(existsSync(file)).toBe(true);
  });
  it('la IA usa exactamente el mismo catálogo', () => {
    expect(capabilities.map(c => c.title)).toEqual(codeEvidence.map(e => e.title));
  });
  it('marca Hecho lo verificado y revierte un Hecho de código sin prueba', () => {
    const ev = codeEvidence.find(e => e.title === 'Nutrición básica')!;
    expect(reconcile([
      { id: '1', title: 'Nutrición básica', status: 'idea', evidence: '' },
      { id: '2', title: 'Visión por IA', status: 'done', evidence: 'Verificado en código · antiguo' },
      { id: '3', title: 'Estabilidad', status: 'idea', evidence: '' },
    ])).toEqual([{ id: '1', status: 'done', evidence: evidenceLabel(ev) }, { id: '2', status: 'pending', evidence: '' }]);
  });
  it.each(neverPlanned.map(e => [e.title, e.file]))('fuera del plan, %s: existe %s', (_t, file) => {
    expect(existsSync(file)).toBe(true);
  });
  it('lo adelantado son las tareas hechas de versiones posteriores, no las de la actual', () => {
    const item = (title: string, version_id: string | null) => ({ title, version_id });
    const items = [item('Dashboard Web', '4.1'), item('Nutrición básica', '1.0'), item('Registro diario de comidas', '1.1'), item('Sin hacer', '1.1'), item('Dashboard Web', null)];
    expect(broughtForward(items, ['1.0', '1.1', '4.1'], '1.0').map(i => i.version_id)).toEqual(['1.1', '4.1']);
  });
  it('la app enseña la misma lista de fuera del plan', () => {
    const swift = readFileSync('native/Autopilot/Features/Admin/RoadmapView.swift', 'utf8');
    for (const { title } of [...codeEvidence, ...neverPlanned]) expect(swift, title).toContain(`"${title}"`);
  });
});
