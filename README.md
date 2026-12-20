# BotaTrades — Estrategia Accel (MQL5, US100)

Expert Advisor para MetaTrader 5 que se desarrolla por fases.

## Estado actual: Fase 6 — gestión de riesgo

La estrategia está completa y coloca órdenes con gestión de riesgo. Puedes desactivar el envío al broker con el parámetro "Enviar órdenes" (modo simulado): se dibuja todo y se calcula el lote, pero no se envía nada.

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

1. Es un tridente de 3 velas: 1 a la izquierda y 1 a la derecha (configurable). En venta, un mínimo; en compra, un máximo.
2. Está entre el precio actual y la línea de H1. En venta: por debajo del precio actual y de la línea de H1.
3. Ninguna vela de M1 posterior cerró más allá de él.

Si no hay ninguno al activarse el rechazo, se vuelve a buscar en cada vela nueva de M1. Si el rechazo falla o se cancela el permiso, la línea se descarta (queda en gris).

### Fase 5: Gap y entrada

Con la línea de estructura marcada, en cada vela nueva de M1:

1. **Ruptura de la estructura:** una vela de M1 **cierra** más allá de la línea. En venta, por debajo.
2. **Gap (FVG) de 3 velas:** se usa el **primero** que se forme en la dirección de la entrada y que cumpla estas condiciones:
   - se formó desde la vela de rechazo de M5;
   - mide al menos el tamaño mínimo (0 por defecto = cualquiera);
   - el precio todavía no volvió a tocar su borde de entrada.

   El Gap puede formarse antes o después del cierre por debajo de la estructura: en cuanto existen los dos, se coloca la orden.

   En venta, el Gap existe si el low de la vela 1 es mayor que el high de la vela 3.
3. **Orden límite en el borde del Gap:**
   - **Entrada:** SELL LIMIT en el borde **inferior** del Gap (en compra, BUY LIMIT en el superior). Se activa cuando el precio vuelve a tocarlo.
   - **Stop Loss:** en el borde **opuesto** del Gap (en venta, el superior), más un margen opcional. El riesgo es el tamaño del Gap.
   - **Take Profit:** el doble del riesgo (relación 1:2).

La orden **caduca** (se anula) si el precio **toca otra línea de H1** o si pasan **5 horas** sin activarse. El motivo de la anulación se escribe en la pestaña *Expertos* del terminal, por ejemplo: `Accel: ORDEN #12345 ANULADA - motivo: caducada: pasaron 5.0 horas sin activarse`. Cuando el precio llega a la mitad del Gap, la entrada se activa y el setup termina: **una entrada por setup**. Mientras haya una posición abierta del EA no se colocan nuevas órdenes.

### Fase 6: gestión de riesgo

Dos modos, a elegir en el parámetro "Modo de riesgo":

| Modo | Qué es fijo | Qué cambia |
|---|---|---|
| **Lote fijo** | El lote | El dinero arriesgado, según la distancia al Stop Loss |
| **Porcentaje de la cuenta** (por defecto, 1 %) | El dinero arriesgado | El lote: grande con un SL corto, pequeño con uno largo |

En modo porcentaje: `lote = (cuenta × % / 100) / pérdida de 1 lote hasta el SL`. La pérdida por lote la calcula MetaTrader (`OrderCalcProfit`), así que sirve para cualquier broker y moneda. El porcentaje se calcula sobre el balance (por defecto) o la equity.

Controles de seguridad:

- El lote se redondea **hacia abajo**, para no arriesgar más de lo pedido.
- Si incluso el **lote mínimo** del broker arriesga más que el porcentaje configurado, **no se opera**.
- **Tope de lote propio** (1 por defecto): con Gaps muy pequeños el SL es corto y el lote calculado puede ser enorme. Con 0 solo se aplica el máximo del broker.
- Si no hay **margen libre** suficiente, no se opera.

Cada orden muestra en el terminal el lote y el riesgo real, por ejemplo: `SELL LIMIT #123 colocada en 21350.0 | SL 21362.0 | TP 21326.0 | lote 0.80 | riesgo 96.00 USD (0.96 %)`.

Las líneas que se rompieron en el pasado, antes de cargar el EA, se dibujan como rotas pero no generan permiso. El estado actual se muestra arriba a la izquierda de la gráfica, y los eventos se registran en la pestaña *Expertos*.

| Dibujo | Significado |
|---|---|
| Línea sólida (roja = máximo, azul = mínimo) | Nivel activo, se extiende a la derecha |
| Línea punteada gris | Nivel roto, termina donde fue roto |
| Línea dorada gruesa + línea dorada discontinua | Setup activo: línea rota y permiso en curso |
| Flecha dorada sobre la línea | Vela de rechazo (gris si falló) |
| Línea morada "Estructura M1" | Piso o techo del tridente en M1 (gris si se descartó) |
| Rectángulo azul claro + línea punteada | Gap y su borde de entrada (gris si se descartó) |
| Líneas naranja / roja / verde | Entrada, Stop Loss y Take Profit de la orden |
| Lo mismo en gris + texto con el motivo | Setup cancelado |

## Estructura

```
MQL5/
├── Experts/Accel/Accel.mq5        # EA (parámetros y eventos)
├── Include/Accel/Tipos.mqh        # enum y struct comunes a todos los módulos
├── Include/Accel/Fractales.mqh    # Reglas del fractal; detección, ruptura y dibujo de niveles
├── Include/Accel/EstructuraM1.mqh # Línea de estructura (tridente) en M1
├── Include/Accel/Gap.mqh          # Gap (FVG) en M1
├── Include/Accel/Orden.mqh        # Orden límite: colocar, vigilar y borrar
├── Include/Accel/Riesgo.mqh       # Gestión de riesgo: cálculo del lote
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
| Velas a la izquierda / derecha del tridente | 1 / 1 | Tridente de 3 velas |
| Velas de búsqueda del tridente | 30 | Cuántas velas hacia atrás se buscan |
| Tamaño mínimo del Gap | 0 | En precio |
| Modo del Stop Loss | Borde opuesto del Gap | O extremo de la barrida |
| Margen del Stop Loss | 0 | Distancia extra, en precio |
| Ratio de beneficio | 2 | TP = riesgo × ratio |
| Caducidad de la orden | 5 horas | 0 = nunca |
| Enviar órdenes | Sí | No = modo simulado (solo dibuja) |
| Modo de riesgo | Porcentaje | Lote fijo o porcentaje de la cuenta |
| Riesgo por operación | 1 % | Solo en modo porcentaje |
| Base del porcentaje | Balance | O equity |
| Lote fijo | 0.10 | Solo en modo lote fijo |
| Tope de lote propio | 1.0 | 0 = solo el máximo del broker |
| Número mágico | 260001 | Identifica las órdenes del EA |
| Colores / mostrar rotos | — | Solo visual |

## Próximas fases

1. ~~Niveles de liquidez en H1~~
2. ~~Ruptura del nivel~~ (permiso de trading)
3. ~~Rechazo en M5~~
4. ~~Línea de estructura (tridente) en M1~~
5. ~~Gap (FVG) en M1 y orden de entrada~~
6. ~~Gestión de riesgo~~
