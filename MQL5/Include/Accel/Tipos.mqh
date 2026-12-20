//+------------------------------------------------------------------+
//|                                                        Tipos.mqh |
//|                      Estrategia Accel - Tipos de datos comunes   |
//+------------------------------------------------------------------+
//| QUÉ HACE ESTE ARCHIVO                                            |
//|  Reúne los enum y struct que usan VARIOS módulos (Fractales,     |
//|  EstructuraM1, Setup). Al tenerlos en un solo sitio, cada módulo |
//|  incluye este archivo y nadie depende de otro solo por un tipo.  |
//+------------------------------------------------------------------+

//====================================================================
// SECCIÓN 1: PROTECCIÓN CONTRA DOBLE INCLUSIÓN
//====================================================================
// Este archivo lo incluyen varios módulos; sin esta protección los
// tipos se definirían varias veces y el compilador daría error.
#ifndef ACCEL_TIPOS_MQH
#define ACCEL_TIPOS_MQH

//====================================================================
// SECCIÓN 2: ENUMERACIONES
//====================================================================

//--- enum: una lista cerrada de valores con nombre.
//--- Es mejor que usar números sueltos (1, -1) porque el código se lee
//--- solo: "NIVEL_MAXIMO" dice más que "1".
//--- El comentario a la derecha de cada valor es el texto que MT5 muestra
//--- en la ventana de parámetros cuando un enum se usa como input.
enum ENUM_TIPO_NIVEL
  {
   NIVEL_MAXIMO =  1,   // Fractal de máximo (liquidez por encima)
   NIVEL_MINIMO = -1    // Fractal de mínimo (liquidez por debajo)
  };

//--- Cómo se considera rota una línea
enum ENUM_MODO_RUPTURA
  {
   RUPTURA_MECHA  = 0,  // Mecha: el precio supera la línea
   RUPTURA_CIERRE = 1   // Cierre: una vela cierra más allá de la línea
  };

//--- Dirección de la operación que se buscará
enum ENUM_DIRECCION
  {
   DIR_NINGUNA =  0,
   DIR_COMPRA  =  1,
   DIR_VENTA   = -1
  };

//--- Dónde se coloca el Stop Loss de la entrada
enum ENUM_MODO_STOP_LOSS
  {
   SL_EXTREMO_BARRIDA = 0,  // Extremo de la barrida (más allá de la línea de H1)
   SL_BORDE_GAP       = 1   // Borde opuesto del Gap (venta: superior)
  };

//--- Cómo se calcula el tamaño de la posición
enum ENUM_MODO_RIESGO
  {
   RIESGO_LOTE_FIJO   = 0,  // Lote fijo
   RIESGO_PORCENTAJE  = 1   // Porcentaje de la cuenta
  };

//--- Sobre qué cantidad se calcula el porcentaje
enum ENUM_BASE_RIESGO
  {
   BASE_BALANCE = 0,        // Balance (sin contar operaciones abiertas)
   BASE_EQUITY  = 1         // Equity (balance + flotante)
  };

//====================================================================
// SECCIÓN 3: ESTRUCTURAS
//====================================================================

//--- struct: agrupa varios datos relacionados en un solo "paquete".
//--- Cada nivel de liquidez tiene un tipo, un precio, una hora, etc.
//--- En vez de manejar 5 arrays sueltos, manejamos un array de SNivel.
//--- (La "S" inicial es una convención para indicar que es un struct.)
struct SNivel
  {
   ENUM_TIPO_NIVEL   tipo;             // Máximo o mínimo
   double            precio;           // High (máximo) o Low (mínimo) de la vela central
   datetime          tiempoFractal;    // Hora de apertura de la vela central del fractal
   bool              roto;             // true cuando la línea ya fue rota
   datetime          tiempoRuptura;    // Momento de la ruptura (0 si no está rota)
  };
// Nota: datetime es un entero con los segundos desde el 01/01/1970.
// Por eso se puede sumar: tiempo + 3600 = una hora después.

#endif // ACCEL_TIPOS_MQH
//+------------------------------------------------------------------+
