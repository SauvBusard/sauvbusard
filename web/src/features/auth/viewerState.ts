export const ZOOM_STEPS = [1, 1.5, 2, 3, 4] as const;

export type ViewerAction = 'zoom_in' | 'zoom_out' | 'fit' | 'rotate';

export interface ViewerState {
  zoom: number;
  turns: 0 | 1 | 2 | 3;
  panX: number;
  panY: number;
}

export const FIT: ViewerState = { zoom: 1, turns: 0, panX: 0, panY: 0 };

export function stepZoom(zoom: number, direction: 1 | -1): number {
  const index = ZOOM_STEPS.findIndex((z) => z >= zoom);
  const current = index < 0 ? ZOOM_STEPS.length - 1 : index;
  const next = direction === 1 ? (ZOOM_STEPS[current]! > zoom ? current : current + 1) : current - 1;
  return ZOOM_STEPS[Math.max(0, Math.min(ZOOM_STEPS.length - 1, next))]!;
}

export function apply(state: ViewerState, action: ViewerAction): ViewerState {
  switch (action) {
    case 'zoom_in': {
      const zoom = stepZoom(state.zoom, 1);
      return zoom === 1 ? { ...state, zoom, panX: 0, panY: 0 } : { ...state, zoom };
    }
    case 'zoom_out': {
      const zoom = stepZoom(state.zoom, -1);
      return zoom === 1 ? { ...state, zoom, panX: 0, panY: 0 } : { ...state, zoom };
    }
    case 'fit':
      return { ...FIT, turns: state.turns };
    case 'rotate':
      return { ...state, turns: ((state.turns + 1) % 4) as ViewerState['turns'], panX: 0, panY: 0 };
  }
}

export function viewerKey(event: { key: string; ctrlKey: boolean; metaKey: boolean; altKey: boolean }): ViewerAction | null {
  if (event.ctrlKey || event.metaKey || event.altKey) return null;
  switch (event.key) {
    case '+':
    case '=':
      return 'zoom_in';
    case '-':
    case '_':
      return 'zoom_out';
    case '0':
      return 'fit';
    case 't':
    case 'T':
      return 'rotate';
    default:
      return null;
  }
}

export function zoomLabel(zoom: number): string {
  return `Zoom ${Math.round(zoom * 100)} %`;
}

export function clampPan(pan: number, zoom: number, extent: number): number {
  const limit = (extent * (zoom - 1)) / 2;
  return Math.max(-limit, Math.min(limit, pan));
}
