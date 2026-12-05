# BotaTrades — Estrategia Accel (MQL5, US100)

Expert Advisor para MetaTrader 5 que se desarrolla por fases.

## Estado actual: Fase 1 — niveles de liquidez

El EA **no abre operaciones** todavía. Solo detecta y dibuja fractales en H1:

- **Fractal de máximo:** la vela central tiene el high más alto de las `N` velas a su izquierda y de las `M` a su derecha.
- **Fractal de mínimo:** lo mismo con el low.
- Por defecto `N = M = 5` (fractal de 11 velas). Ambos valores son parámetros.
- Las velas de la izquierda deben ser **estrictamente** menores y las de la derecha **menores o iguales**. Así, en un doble techo exacto solo cuenta el primer máximo.
- Un fractal se confirma cuando cierran las `M` velas de la derecha. Con H1 y `M = 5`, son 5 horas de retraso.

Cada nivel se guarda en una lista. Si sale de la ventana de análisis no se pierde: sigue vivo hasta que el precio lo barre.

| Dibujo | Significado |
|---|---|
| Línea sólida (roja = máximo, azul = mínimo) | Nivel activo, se extiende a la derecha |
| Línea punteada gris | Nivel barrido, termina donde fue barrido |

> "Barrido" es **provisional**: por ahora significa que la mecha supera el nivel. La regla exacta de ruptura de la estrategia está pendiente de definir.

## Estructura

```
MQL5/
├── Experts/Accel/Accel.mq5        # EA (parámetros y eventos)
└── Include/Accel/Fractales.mqh    # Detección, almacenamiento y dibujo de niveles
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
| Colores / mostrar barridos | — | Solo visual |

## Próximas fases

1. ~~Niveles de liquidez en H1~~
2. Ruptura del nivel y rechazo en M5
3. Línea de estructura (tridente) en M1
4. Gap (FVG) en M1 y orden de entrada
5. Gestión de riesgo
