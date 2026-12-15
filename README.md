# BotaTrades — Estrategia Accel (MQL5, US100)

Expert Advisor para MetaTrader 5 que se desarrolla por fases.

## Estado actual: Fase 4 — estructura en M1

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

- pasan las velas de la ventana **sin rechazo** (fase 3);
- el precio se aleja más de la **distancia máxima** (si está configurada): es una ruptura real, no una barrida;
- el precio **toca otra línea activa** (reinicio);
- se **rompe otra línea**: el permiso pasa a la nueva.

### Fase 3: rechazo en M5

Tras la ruptura se abre una **ventana de 5 velas de M5**. La vela 1 es la que contiene la ruptura.

- **Rechazo activo:** dentro de la ventana, una vela **en contra** vuelve por dentro de la línea. En una venta, el precio está por debajo de la línea y por debajo de la apertura de la vela (vela bajista). **No hace falta que cierre por dentro**: el rechazo se activa en ese momento.
- **Rechazo confirmado:** esa vela cierra sin salir de la línea.
- **Rechazo fallido:** esa vela (o una posterior) **cierra por fuera** de la línea. En una venta, por encima. Se vuelve a esperar otro rechazo mientras quede ventana.
- **Ventana agotada:** si pasan las 5 velas sin un rechazo activo, se cancela el permiso.

### Fase 4: estructura en M1

Al activarse el rechazo en M5 se marca en M1 la **línea del tridente**: un piso en venta, un techo en compra. El precio debe quedar entre esa línea y la línea de H1 rota.

Se elige el tridente **más reciente** que cumpla todo esto:

1. Es un fractal de mínimo (venta) o de máximo (compra) con 3 velas a la izquierda y 1 a la derecha, valores configurables.
2. Está entre el precio actual y la línea de H1. En venta: por debajo del precio actual y de la línea de H1.
3. Ninguna vela de M1 posterior cerró más allá de él.

Si no hay ninguno al activarse el rechazo, se vuelve a buscar en cada vela nueva de M1. Si el rechazo falla o se cancela el permiso, la línea se descarta (queda en gris).

Las líneas que se rompieron en el pasado, antes de cargar el EA, se dibujan como rotas pero no generan permiso. El estado actual se muestra arriba a la izquierda de la gráfica, y los eventos se registran en la pestaña *Expertos*.

| Dibujo | Significado |
|---|---|
| Línea sólida (roja = máximo, azul = mínimo) | Nivel activo, se extiende a la derecha |
| Línea punteada gris | Nivel roto, termina donde fue roto |
| Línea dorada gruesa + línea dorada discontinua | Setup activo: línea rota y permiso en curso |
| Flecha dorada sobre la línea | Vela de rechazo (gris si falló) |
| Línea morada "Estructura M1" | Piso o techo del tridente en M1 (gris si se descartó) |
| Lo mismo en gris + texto con el motivo | Setup cancelado |

## Estructura

```
MQL5/
├── Experts/Accel/Accel.mq5        # EA (parámetros y eventos)
├── Include/Accel/Tipos.mqh        # enum y struct comunes a todos los módulos
├── Include/Accel/Fractales.mqh    # Reglas del fractal; detección, ruptura y dibujo de niveles
├── Include/Accel/EstructuraM1.mqh # Línea de estructura (tridente) en M1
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
| Temporalidad del rechazo | M5 | Vela que vuelve por dentro de la línea |
| Velas máximas para el rechazo | 5 (0 = sin límite) | Ventana tras la ruptura |
| Temporalidad del tridente | M1 | Donde se marca la línea de estructura |
| Velas a la izquierda / derecha del tridente | 3 / 1 | Relevancia y confirmación del tridente |
| Velas de búsqueda del tridente | 30 | Cuántas velas hacia atrás se buscan |
| Colores / mostrar rotos | — | Solo visual |

## Próximas fases

1. ~~Niveles de liquidez en H1~~
2. ~~Ruptura del nivel~~ (permiso de trading)
3. ~~Rechazo en M5~~
4. ~~Línea de estructura (tridente) en M1~~
5. Gap (FVG) en M1 y orden de entrada
6. Gestión de riesgo
