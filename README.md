# BotaTrades — Estrategia Accel (MQL5, US100)

Expert Advisor para MetaTrader 5 que se desarrolla por fases.

## Estado actual: Fase 2 — ruptura de líneas

El EA **no abre operaciones** todavía.

### Fase 1: niveles de liquidez

Detecta y dibuja fractales en H1:

- **Fractal de máximo:** la vela central tiene el high más alto de las `N` velas a su izquierda y de las `M` a su derecha.
- **Fractal de mínimo:** lo mismo con el low.
- Por defecto `N = M = 5` (fractal de 11 velas). Ambos valores son parámetros.
- Las velas de la izquierda deben ser **estrictamente** menores y las de la derecha **menores o iguales**. Así, en un doble techo exacto solo cuenta el primer máximo.
- Un fractal se confirma cuando cierran las `M` velas de la derecha. Con H1 y `M = 5`, son 5 horas de retraso.

Cada nivel se guarda en una lista. Si sale de la ventana de análisis no se pierde: sigue vivo hasta que el precio lo rompe.

### Fase 2: ruptura y permiso de trading

- **Modo cierre** (por defecto): la línea se rompe cuando una vela de M5 **cierra** más allá de ella.
- **Modo mecha**: basta con que el precio la supere.
- **Distancia mínima** (opcional): el cierre o el precio debe pasar la línea por al menos esa distancia, en unidades de precio.

Cuando se rompe una línea **en tiempo real** se activa el **permiso de trading**:

- Si se rompe un máximo, se busca **VENTA**. Si se rompe un mínimo, se busca **COMPRA**.
- Si se rompen varias líneas a la vez, se toma la más alejada.

El permiso se cancela cuando:

- el precio se aleja más de la **distancia máxima** (si está configurada): es una ruptura real, no una barrida;
- el precio **toca otra línea activa** (reinicio);
- se **rompe otra línea**: el permiso pasa a la nueva.

Las líneas que se rompieron en el pasado, antes de cargar el EA, se dibujan como rotas pero no generan permiso. El estado actual se muestra arriba a la izquierda de la gráfica, y los eventos se registran en la pestaña *Expertos*.

| Dibujo | Significado |
|---|---|
| Línea sólida (roja = máximo, azul = mínimo) | Nivel activo, se extiende a la derecha |
| Línea punteada gris | Nivel roto, termina donde fue roto |
| Línea dorada gruesa + línea dorada discontinua | Setup activo: línea rota y permiso en curso |
| Lo mismo en gris + texto con el motivo | Setup cancelado |

## Estructura

```
MQL5/
├── Experts/Accel/Accel.mq5        # EA (parámetros y eventos)
├── Include/Accel/Fractales.mqh    # Detección, almacenamiento, ruptura y dibujo de niveles
└── Include/Accel/Setup.mqh        # Máquina de estados de la estrategia (permiso de trading)
```

## Instalación

1. En MetaTrader 5: **Archivo → Abrir carpeta de datos**.
2. Copia el contenido de la carpeta `MQL5/` de este repositorio dentro de la carpeta `MQL5/` de MetaTrader, respetando las subcarpetas.
3. Abre `Experts/Accel/Accel.mq5` en MetaEditor y compila (F7).
4. Arrástralo a una gráfica de US100 (sirve cualquier temporalidad; los niveles se calculan en H1).

## Parámetros

| Parámetro | Por defecto | Descripción |
|---|---|---|
| Temporalidad de los niveles | H1 | Donde se buscan los fractales |
| Velas a la izquierda | 5 | Relevancia del nivel |
| Velas a la derecha | 5 | Confirmación (retraso) |
| Velas hacia atrás | 100 | Ventana inicial de búsqueda |
| Modo de ruptura | Cierre | Cierre de vela o mecha |
| Vela de cierre | M5 | Temporalidad de la vela que confirma (modo cierre) |
| Distancia mínima | 0 | Cuánto debe pasar la línea para contar como ruptura |
| Distancia máxima | 0 (sin límite) | Si el precio se aleja más, se cancela el permiso |
| Colores / mostrar rotos | — | Solo visual |

## Próximas fases

1. ~~Niveles de liquidez en H1~~
2. ~~Ruptura del nivel~~ (permiso de trading)
3. Rechazo en M5
4. Línea de estructura (tridente) en M1
5. Gap (FVG) en M1 y orden de entrada
6. Gestión de riesgo
