//+------------------------------------------------------------------+
//|                                                    Fractales.mqh |
//|                 Estrategia Accel - Niveles de liquidez (fractales)|
//+------------------------------------------------------------------+
//| QUÉ HACE ESTE ARCHIVO                                            |
//|  1. Busca fractales en una temporalidad (H1 por defecto).        |
//|  2. Guarda cada fractal como un "nivel" en una lista, para no    |
//|     perderlo aunque salga de la ventana de velas analizada.      |
//|  3. Detecta cuándo el precio rompe cada nivel.                   |
//|  4. Dibuja los niveles en la gráfica.                            |
//|                                                                  |
//| QUÉ ES UN ARCHIVO .mqh                                           |
//|  Es un archivo de "inclusión" (header). No se ejecuta solo: el   |
//|  EA lo incorpora con #include y el compilador pega su contenido  |
//|  en ese punto. Sirve para separar el código en módulos.          |
//+------------------------------------------------------------------+

//====================================================================
// SECCIÓN 1: PROTECCIÓN CONTRA DOBLE INCLUSIÓN
//====================================================================
// #ifndef / #define / #endif son directivas del preprocesador.
// Si dos archivos hacen #include de este mismo archivo, sin esta
// protección el compilador vería las clases dos veces y daría error
// de "redefinición". La primera vez ACCEL_FRACTALES_MQH no existe,
// así que se define y se compila el contenido; la segunda vez ya
// existe y todo hasta #endif se ignora.
#ifndef ACCEL_FRACTALES_MQH
#define ACCEL_FRACTALES_MQH

//====================================================================
// SECCIÓN 2: TIPOS DE DATOS PROPIOS (enum y struct)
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

//====================================================================
// SECCIÓN 3: DECLARACIÓN DE LA CLASE
//====================================================================
// Una clase junta DATOS (variables miembro) y FUNCIONES (métodos) que
// trabajan con esos datos. Aquí solo se "declara" qué tiene la clase;
// el código de cada método se escribe más abajo (secciones 4 a 10).
//
// private: solo la propia clase puede usarlo. Protege el estado interno
//          para que el EA no lo modifique por error.
// public:  lo que el EA sí puede llamar (la "interfaz" de la clase).
//
// Convención de nombres: las variables miembro empiezan con "m_"
// (de "member") para distinguirlas de las variables locales.
class CFractales
  {
private:
   //--- Configuración de los fractales
   string            m_simbolo;                  // Símbolo a analizar (ej. "US100")
   ENUM_TIMEFRAMES   m_temporalidadNiveles;      // Temporalidad de los fractales (H1)
   int               m_velasIzquierda;           // Velas a la izquierda (más antiguas)
   int               m_velasDerecha;             // Velas a la derecha (confirman el fractal)
   int               m_velasHistorial;           // Velas hacia atrás donde se buscan fractales

   //--- Configuración del dibujo
   string            m_prefijoObjetos;           // Prefijo del nombre de los objetos gráficos
   color             m_colorMaximo;
   color             m_colorMinimo;
   color             m_colorRoto;
   bool              m_mostrarRotos;

   //--- Configuración de la ruptura
   ENUM_MODO_RUPTURA m_modoRuptura;
   ENUM_TIMEFRAMES   m_temporalidadRuptura;      // Vela de cierre en modo cierre (M5)
   double            m_distanciaMinima;          // Distancia mínima más allá de la línea (precio)

   //--- Estado interno
   SNivel            m_niveles[];                // Lista de niveles. [] sin tamaño = array dinámico
   int               m_indicesRotosRecientes[];  // Niveles rotos en la última llamada a Actualizar()
   datetime          m_aperturaUltimaVelaNiveles;// Para detectar vela nueva en H1
   datetime          m_aperturaUltimaVelaRuptura;// Para detectar vela nueva en M5

   //--- Métodos internos
   //--- "const" al final = el método NO modifica ninguna variable miembro.
   //--- "const MqlRates &velas[]" = recibe el array por referencia (&),
   //---   sin copiarlo, y "const" garantiza que no se modifica.
   //---   En MQL5 los arrays SIEMPRE se pasan por referencia.
   bool              EsFractalMaximo(const MqlRates &velas[],const int desplazamientoCentral) const;
   bool              EsFractalMinimo(const MqlRates &velas[],const int desplazamientoCentral) const;
   bool              ExisteNivel(const ENUM_TIPO_NIVEL tipo,const datetime tiempoFractal) const;
   int               AgregarNivel(const ENUM_TIPO_NIVEL tipo,const double precio,const datetime tiempoFractal);
   bool              SuperaNivel(const int indiceNivel,const double precioAlto,const double precioBajo) const;
   void              MarcarRoto(const int indiceNivel,const datetime momentoRuptura);
   void              BuscarRupturaHistorica(const int indiceNivel);
   int               EscanearFractales();
   bool              RevisarRupturasEnVivo();
   void              DibujarNivel(const int indiceNivel);
   string            NombreObjeto(const int indiceNivel,const string sufijo) const;

public:
   //--- Constructor: se ejecuta solo al crear el objeto. Mismo nombre que la clase.
                     CFractales();
   //--- Destructor: se ejecuta al destruirse el objeto. "~" + nombre de la clase.
   //--- Las llaves {} vacías significan que no hace nada especial.
                    ~CFractales() {}

   void              Configurar(const string simbolo,const ENUM_TIMEFRAMES temporalidadNiveles,
                                const int velasIzquierda,const int velasDerecha,const int velasHistorial,
                                const string prefijoObjetos,const color colorMaximo,const color colorMinimo,
                                const color colorRoto,const bool mostrarRotos);
   void              ConfigurarRuptura(const ENUM_MODO_RUPTURA modoRuptura,
                                       const ENUM_TIMEFRAMES temporalidadRuptura,
                                       const double distanciaMinima);
   bool              Actualizar();
   void              Limpiar();

   //--- Métodos cortos definidos en la misma línea (métodos "inline")
   int               TotalNiveles() const        { return ArraySize(m_niveles); }
   ENUM_MODO_RUPTURA ModoRuptura() const         { return m_modoRuptura; }
   ENUM_TIMEFRAMES   TemporalidadRuptura() const { return m_temporalidadRuptura; }
   bool              ObtenerNivel(const int indiceNivel,SNivel &nivel) const;
   int               ObtenerRupturasRecientes(int &indices[]) const;
  };

//====================================================================
// SECCIÓN 4: CONSTRUCTOR Y CONFIGURACIÓN
//====================================================================

//--- "CFractales::CFractales()" se lee "el método CFractales de la clase
//--- CFractales". El operador :: indica a qué clase pertenece el método.
//--- Lo que va después de ":" es la LISTA DE INICIALIZACIÓN: da un valor
//--- inicial a cada variable miembro antes de entrar en las llaves.
//--- Es importante porque en MQL5 las variables no inicializadas pueden
//--- contener basura.
CFractales::CFractales() : m_simbolo(""),
                           m_temporalidadNiveles(PERIOD_H1),
                           m_velasIzquierda(5),
                           m_velasDerecha(5),
                           m_velasHistorial(100),
                           m_prefijoObjetos("ACCEL_"),
                           m_colorMaximo(clrTomato),
                           m_colorMinimo(clrDodgerBlue),
                           m_colorRoto(clrGray),
                           m_mostrarRotos(true),
                           m_modoRuptura(RUPTURA_CIERRE),
                           m_temporalidadRuptura(PERIOD_M5),
                           m_distanciaMinima(0.0),
                           m_aperturaUltimaVelaNiveles(0),
                           m_aperturaUltimaVelaRuptura(0)
  {
  }

//+------------------------------------------------------------------+
//| Guarda los parámetros del EA dentro del objeto.                  |
//| Los parámetros llevan "const" porque la función no los cambia.   |
//+------------------------------------------------------------------+
void CFractales::Configurar(const string simbolo,const ENUM_TIMEFRAMES temporalidadNiveles,
                            const int velasIzquierda,const int velasDerecha,const int velasHistorial,
                            const string prefijoObjetos,const color colorMaximo,const color colorMinimo,
                            const color colorRoto,const bool mostrarRotos)
  {
   m_simbolo             = simbolo;
   m_temporalidadNiveles = temporalidadNiveles;
   m_velasIzquierda      = velasIzquierda;
   m_velasDerecha        = velasDerecha;
   m_velasHistorial      = velasHistorial;
   m_prefijoObjetos      = prefijoObjetos;
   m_colorMaximo         = colorMaximo;
   m_colorMinimo         = colorMinimo;
   m_colorRoto           = colorRoto;
   m_mostrarRotos        = mostrarRotos;

//--- Reinicia el estado: lista vacía y "ninguna vela procesada todavía"
   m_aperturaUltimaVelaNiveles = 0;
   m_aperturaUltimaVelaRuptura = 0;
   ArrayFree(m_niveles);                 // ArrayFree vacía un array dinámico y libera memoria
   ArrayFree(m_indicesRotosRecientes);
  }

//+------------------------------------------------------------------+
void CFractales::ConfigurarRuptura(const ENUM_MODO_RUPTURA modoRuptura,
                                   const ENUM_TIMEFRAMES temporalidadRuptura,
                                   const double distanciaMinima)
  {
   m_modoRuptura         = modoRuptura;
   m_temporalidadRuptura = temporalidadRuptura;
   m_distanciaMinima     = MathMax(distanciaMinima,0.0);   // MathMax devuelve el mayor: evita negativos
  }

//====================================================================
// SECCIÓN 5: REGLAS DEL FRACTAL
//====================================================================
// El array "velas" viene en MODO SERIE (ver sección 7):
//   velas[0] = vela actual (en formación)
//   velas[1] = la última vela cerrada
//   velas[2] = la anterior, etc.
// Por eso, desde la vela central:
//   desplazamientoCentral + n  => velas a la IZQUIERDA (más antiguas)
//   desplazamientoCentral - n  => velas a la DERECHA (más recientes)
//
// Regla de empates: a la izquierda las vecinas deben ser ESTRICTAMENTE
// menores, a la derecha pueden ser IGUALES. Así, en un doble techo
// exacto solo cuenta el primer máximo y no se dibujan dos líneas.

//+------------------------------------------------------------------+
//| ¿La vela central tiene el High más alto de sus vecinas?          |
//+------------------------------------------------------------------+
bool CFractales::EsFractalMaximo(const MqlRates &velas[],const int desplazamientoCentral) const
  {
   const double maximoCentral = velas[desplazamientoCentral].high;

//--- CONTROL: velas a la izquierda. Si alguna llega al máximo central, no es fractal.
//--- Bucle for: (inicio; condición para seguir; incremento)
   for(int distancia = 1; distancia <= m_velasIzquierda; distancia++)
      if(velas[desplazamientoCentral + distancia].high >= maximoCentral)
         return(false);   // "return" sale de la función en ese momento

//--- CONTROL: velas a la derecha. Si alguna lo supera, no es fractal.
   for(int distancia = 1; distancia <= m_velasDerecha; distancia++)
      if(velas[desplazamientoCentral - distancia].high > maximoCentral)
         return(false);

//--- Pasó todos los controles
   return(true);
  }
// Nota de sintaxis: return(x) y return x son equivalentes en MQL5.
// Los paréntesis son solo un estilo habitual en el código de MetaQuotes.

//+------------------------------------------------------------------+
//| ¿La vela central tiene el Low más bajo de sus vecinas?           |
//| Misma lógica que EsFractalMaximo pero con los mínimos.           |
//+------------------------------------------------------------------+
bool CFractales::EsFractalMinimo(const MqlRates &velas[],const int desplazamientoCentral) const
  {
   const double minimoCentral = velas[desplazamientoCentral].low;

   for(int distancia = 1; distancia <= m_velasIzquierda; distancia++)
      if(velas[desplazamientoCentral + distancia].low <= minimoCentral)
         return(false);

   for(int distancia = 1; distancia <= m_velasDerecha; distancia++)
      if(velas[desplazamientoCentral - distancia].low < minimoCentral)
         return(false);

   return(true);
  }

//====================================================================
// SECCIÓN 6: GESTIÓN DE LA LISTA DE NIVELES
//====================================================================

//+------------------------------------------------------------------+
//| ¿Ya tenemos este nivel guardado?                                 |
//| Evita duplicados: cada vela nueva de H1 se vuelve a escanear la  |
//| ventana completa, así que los fractales viejos aparecen de nuevo.|
//| Un nivel se identifica por su tipo + la hora de su vela central. |
//+------------------------------------------------------------------+
bool CFractales::ExisteNivel(const ENUM_TIPO_NIVEL tipo,const datetime tiempoFractal) const
  {
   const int totalNiveles = ArraySize(m_niveles);   // ArraySize = número de elementos
   for(int indiceNivel = 0; indiceNivel < totalNiveles; indiceNivel++)
      if(m_niveles[indiceNivel].tipo == tipo && m_niveles[indiceNivel].tiempoFractal == tiempoFractal)
         return(true);
   return(false);
  }

//+------------------------------------------------------------------+
//| Añade un nivel al final de la lista y devuelve su índice.        |
//+------------------------------------------------------------------+
int CFractales::AgregarNivel(const ENUM_TIPO_NIVEL tipo,const double precio,const datetime tiempoFractal)
  {
   const int indiceNuevo = ArraySize(m_niveles);   // El nuevo elemento irá en la última posición

//--- ArrayResize(array, nuevoTamaño, reserva)
//--- La "reserva" (50) pide memoria extra por adelantado, para no tener
//--- que pedir memoria cada vez que se agrega un solo elemento.
   ArrayResize(m_niveles,indiceNuevo + 1,50);

//--- Acceso a los campos de un struct con el punto: array[i].campo
   m_niveles[indiceNuevo].tipo          = tipo;
   m_niveles[indiceNuevo].precio        = precio;
   m_niveles[indiceNuevo].tiempoFractal = tiempoFractal;
   m_niveles[indiceNuevo].roto          = false;
   m_niveles[indiceNuevo].tiempoRuptura = 0;
   return(indiceNuevo);
  }

//====================================================================
// SECCIÓN 7: RECUPERACIÓN DE DATOS Y ESCANEO DE FRACTALES
//====================================================================

//+------------------------------------------------------------------+
//| Busca fractales en las últimas m_velasHistorial velas.           |
//| Devuelve -1 si los datos aún no están listos, o el número de     |
//| niveles nuevos encontrados.                                      |
//+------------------------------------------------------------------+
int CFractales::EscanearFractales()
  {
//--- RECUPERACIÓN DE DATOS ------------------------------------------
//--- MqlRates es un struct de MQL5 con los datos de una vela:
//---   time, open, high, low, close, tick_volume, spread, real_volume
   MqlRates velas[];

//--- ArraySetAsSeries(array, true) invierte el orden de los índices:
//--- velas[0] pasa a ser la vela MÁS RECIENTE. Es lo natural en trading
//--- ("la vela 1" = la última cerrada).
   ArraySetAsSeries(velas,true);

//--- Necesitamos el historial + las velas de la izquierda de la más antigua
//--- + la vela 0 (la que está en formación).
   const int velasNecesarias = m_velasHistorial + m_velasIzquierda + 1;

//--- CopyRates(símbolo, temporalidad, desdeDesplazamiento, cantidad, destino)
//--- Copia velas de CUALQUIER temporalidad, aunque el EA esté en otra gráfica.
//--- Devuelve cuántas copió, o -1 si hubo error (p. ej. historial sin cargar).
   const int velasCopiadas = CopyRates(m_simbolo,m_temporalidadNiveles,0,velasNecesarias,velas);

//--- CONTROL: datos suficientes para formar al menos un fractal
   if(velasCopiadas < m_velasIzquierda + m_velasDerecha + 2)
      return(-1);

//--- ESCANEO ---------------------------------------------------------
//--- La vela 0 está en formación. Para que las velas de la derecha estén
//--- todas CERRADAS, la vela central debe estar como mínimo en
//--- m_velasDerecha + 1. La más antigua posible deja sitio a las de la izquierda.
   const int desplazamientoMasReciente = m_velasDerecha + 1;
   const int desplazamientoMasAntiguo  = velasCopiadas - 1 - m_velasIzquierda;
   int nivelesNuevos = 0;

//--- Se recorre de la más antigua a la más reciente para que la lista
//--- quede en orden cronológico.
   for(int desplazamiento = desplazamientoMasAntiguo; desplazamiento >= desplazamientoMasReciente; desplazamiento--)
     {
      //--- && es el "Y" lógico. Si la primera parte es falsa, la segunda
      //--- ni se evalúa (evaluación en cortocircuito).
      //--- ! es la negación: !ExisteNivel(...) = "no existe".
      if(EsFractalMaximo(velas,desplazamiento) && !ExisteNivel(NIVEL_MAXIMO,velas[desplazamiento].time))
        {
         const int indiceNuevo = AgregarNivel(NIVEL_MAXIMO,velas[desplazamiento].high,velas[desplazamiento].time);
         DibujarNivel(indiceNuevo);
         BuscarRupturaHistorica(indiceNuevo);
         nivelesNuevos++;
        }
      //--- Una misma vela puede ser fractal de máximo Y de mínimo a la vez
      //--- (vela muy grande), por eso no se usa "else".
      if(EsFractalMinimo(velas,desplazamiento) && !ExisteNivel(NIVEL_MINIMO,velas[desplazamiento].time))
        {
         const int indiceNuevo = AgregarNivel(NIVEL_MINIMO,velas[desplazamiento].low,velas[desplazamiento].time);
         DibujarNivel(indiceNuevo);
         BuscarRupturaHistorica(indiceNuevo);
         nivelesNuevos++;
        }
     }
   return(nivelesNuevos);
  }

//====================================================================
// SECCIÓN 8: DETECCIÓN DE RUPTURAS
//====================================================================

//+------------------------------------------------------------------+
//| ¿El precio pasó la línea más la distancia mínima?                |
//| En modo mecha se pasa el Bid como alto y bajo.                   |
//| En modo cierre se pasa el cierre de la vela como alto y bajo.    |
//+------------------------------------------------------------------+
bool CFractales::SuperaNivel(const int indiceNivel,const double precioAlto,const double precioBajo) const
  {
   if(m_niveles[indiceNivel].tipo == NIVEL_MAXIMO)
      return(precioAlto > m_niveles[indiceNivel].precio + m_distanciaMinima);
   return(precioBajo < m_niveles[indiceNivel].precio - m_distanciaMinima);
  }

//+------------------------------------------------------------------+
void CFractales::MarcarRoto(const int indiceNivel,const datetime momentoRuptura)
  {
   m_niveles[indiceNivel].roto          = true;
   m_niveles[indiceNivel].tiempoRuptura = momentoRuptura;
   DibujarNivel(indiceNivel);   // Redibuja la línea como rota (gris, punteada)
  }

//+------------------------------------------------------------------+
//| Al detectar un nivel nuevo, revisa si ya fue roto en el pasado.  |
//| Estas rupturas NO generan permiso de trading: solo se dibujan.   |
//+------------------------------------------------------------------+
void CFractales::BuscarRupturaHistorica(const int indiceNivel)
  {
//--- Operador ternario:  condición ? valorSiVerdadero : valorSiFalso
//--- Es un "if" compacto que devuelve un valor.
   const ENUM_TIMEFRAMES temporalidadRevision = (m_modoRuptura == RUPTURA_CIERRE)
                                                ? m_temporalidadRuptura
                                                : m_temporalidadNiveles;

//--- Solo interesan las velas posteriores a la vela central.
//--- PeriodSeconds(temporalidad) = duración de una vela en segundos (H1 = 3600).
   const datetime inicioRevision        = m_niveles[indiceNivel].tiempoFractal + PeriodSeconds(m_temporalidadNiveles);
   const datetime aperturaVelaEnFormacion = iTime(m_simbolo,temporalidadRevision,0);

//--- RECUPERACIÓN DE DATOS ------------------------------------------
//--- Otra forma de CopyRates: por rango de fechas (desde, hasta).
//--- Aquí NO usamos ArraySetAsSeries, así que el orden es cronológico:
//--- velas[0] = la más antigua del rango.
   MqlRates velas[];
   const int velasCopiadas = CopyRates(m_simbolo,temporalidadRevision,inicioRevision,TimeCurrent(),velas);

//--- Si velasCopiadas es -1 (error), el bucle simplemente no se ejecuta.
   for(int indiceVela = 0; indiceVela < velasCopiadas; indiceVela++)
     {
      if(m_modoRuptura == RUPTURA_CIERRE)
        {
         //--- CONTROL: la vela en formación todavía no tiene cierre definitivo
         if(velas[indiceVela].time >= aperturaVelaEnFormacion)
            break;   // "break" sale del bucle

         if(SuperaNivel(indiceNivel,velas[indiceVela].close,velas[indiceVela].close))
           {
            //--- La ruptura ocurre al CERRAR la vela = apertura + duración
            MarcarRoto(indiceNivel,velas[indiceVela].time + PeriodSeconds(temporalidadRevision));
            return;
           }
        }
      else   // Modo mecha: basta con que el High/Low de la vela pase la línea
         if(SuperaNivel(indiceNivel,velas[indiceVela].high,velas[indiceVela].low))
           {
            MarcarRoto(indiceNivel,velas[indiceVela].time);
            return;
           }
     }
  }

//+------------------------------------------------------------------+
//| Rupturas en tiempo real.                                         |
//|  - Mecha:  en cada tick, el Bid supera la línea.                 |
//|  - Cierre: al abrir una vela nueva de M5, la vela recién cerrada |
//|            cerró más allá de la línea.                           |
//+------------------------------------------------------------------+
bool CFractales::RevisarRupturasEnVivo()
  {
   double   precioAlto, precioBajo;   // Se pueden declarar varias variables en una línea
   datetime momentoRuptura;

   if(m_modoRuptura == RUPTURA_MECHA)
     {
      //--- RECUPERACIÓN DE DATOS: precio actual
      //--- SymbolInfoDouble(símbolo, propiedad) lee datos del símbolo.
      //--- SYMBOL_BID = precio de venta actual (el que dibuja la gráfica).
      const double precioBid = SymbolInfoDouble(m_simbolo,SYMBOL_BID);
      if(precioBid <= 0.0)
         return(false);
      precioAlto     = precioBid;
      precioBajo     = precioBid;
      momentoRuptura = TimeCurrent();   // Hora del servidor del último tick
     }
   else
     {
      //--- DETECCIÓN DE VELA NUEVA ----------------------------------
      //--- iTime(símbolo, temporalidad, desplazamiento) = hora de apertura de esa vela.
      //--- Si la apertura de la vela 0 cambió respecto a la guardada, es que
      //--- empezó una vela nueva y la vela 1 acaba de cerrar.
      //--- Es la técnica estándar en MQL5 para ejecutar algo "una vez por vela".
      const datetime aperturaVelaActual = iTime(m_simbolo,m_temporalidadRuptura,0);
      if(aperturaVelaActual == 0 || aperturaVelaActual == m_aperturaUltimaVelaRuptura)
         return(false);   // Misma vela que antes: nada que revisar

      //--- iClose(símbolo, temporalidad, desplazamiento) = precio de cierre
      const double cierreVelaCerrada = iClose(m_simbolo,m_temporalidadRuptura,1);
      if(cierreVelaCerrada <= 0.0)
         return(false);

      m_aperturaUltimaVelaRuptura = aperturaVelaActual;
      precioAlto     = cierreVelaCerrada;
      precioBajo     = cierreVelaCerrada;
      momentoRuptura = aperturaVelaActual;   // La vela cerró justo cuando abrió la nueva
     }

//--- CONTROL: revisar cada nivel que siga activo
   bool hayCambios = false;
   const int totalNiveles = ArraySize(m_niveles);
   for(int indiceNivel = 0; indiceNivel < totalNiveles; indiceNivel++)
     {
      //--- || es el "O" lógico. "continue" salta al siguiente ciclo del bucle.
      if(m_niveles[indiceNivel].roto || !SuperaNivel(indiceNivel,precioAlto,precioBajo))
         continue;

      MarcarRoto(indiceNivel,momentoRuptura);

      //--- Se apunta en la lista de rupturas recientes para que el Setup
      //--- (la máquina de estados) se entere y active el permiso.
      const int cantidadActual = ArraySize(m_indicesRotosRecientes);
      ArrayResize(m_indicesRotosRecientes,cantidadActual + 1);
      m_indicesRotosRecientes[cantidadActual] = indiceNivel;
      hayCambios = true;
     }
   return(hayCambios);
  }

//====================================================================
// SECCIÓN 9: PUNTO DE ENTRADA (lo que llama el EA)
//====================================================================

//+------------------------------------------------------------------+
//| Llamar en OnTick y OnTimer.                                      |
//| Devuelve true si hubo cambios en el dibujo.                      |
//+------------------------------------------------------------------+
bool CFractales::Actualizar()
  {
//--- Las rupturas "recientes" son solo las de esta llamada
   ArrayResize(m_indicesRotosRecientes,0);

//--- CONTROL: datos de H1 disponibles
   const datetime aperturaVelaActual = iTime(m_simbolo,m_temporalidadNiveles,0);
   if(aperturaVelaActual == 0)
      return(false);   // Historial aún no cargado: se reintenta en el próximo tick

   bool hayCambios = false;

//--- Escaneo de fractales: solo cuando empieza una vela nueva de H1,
//--- porque un fractal solo puede confirmarse al cerrar una vela.
   if(aperturaVelaActual != m_aperturaUltimaVelaNiveles)
     {
      const int nivelesNuevos = EscanearFractales();
      if(nivelesNuevos < 0)
         return(false);   // Error de datos: no se guarda la vela para reintentar
      m_aperturaUltimaVelaNiveles = aperturaVelaActual;
      hayCambios = (nivelesNuevos > 0);
     }

//--- Rupturas: en cada llamada (cada tick)
   if(RevisarRupturasEnVivo())
      hayCambios = true;
   return(hayCambios);
  }

//====================================================================
// SECCIÓN 10: DIBUJO EN LA GRÁFICA
//====================================================================
// Los objetos gráficos se crean con ObjectCreate y se identifican por su
// NOMBRE (único en la gráfica). Luego se configuran con:
//   ObjectSetInteger(gráfica, nombre, propiedad, valor)  -> colores, estilos, bool...
//   ObjectSetString (gráfica, nombre, propiedad, texto)  -> textos, tooltips
//   ObjectMove      (gráfica, nombre, punto, tiempo, precio) -> mover un punto
// El primer parámetro 0 significa "la gráfica actual".
// Los objetos se ubican por TIEMPO y PRECIO, no por número de vela; por
// eso una línea calculada en H1 se ve bien en una gráfica de M1.

//+------------------------------------------------------------------+
//| Nombre único del objeto: prefijo + tipo + hora del fractal.      |
//| Ej: "ACCEL_NIV_MAX_1733400000_L"                                 |
//+------------------------------------------------------------------+
string CFractales::NombreObjeto(const int indiceNivel,const string sufijo) const
  {
   const string textoTipo = (m_niveles[indiceNivel].tipo == NIVEL_MAXIMO) ? "MAX_" : "MIN_";
//--- (long) es una conversión de tipo (cast): datetime -> entero largo
   return(m_prefijoObjetos + textoTipo + IntegerToString((long)m_niveles[indiceNivel].tiempoFractal) + "_" + sufijo);
  }

//+------------------------------------------------------------------+
//| Línea horizontal desde el fractal:                               |
//|  - activa: sólida, se extiende hacia la derecha                  |
//|  - rota:   punteada y gris, termina donde fue rota               |
//+------------------------------------------------------------------+
void CFractales::DibujarNivel(const int indiceNivel)
  {
   SNivel nivel = m_niveles[indiceNivel];   // Copia local para escribir menos
   const string nombreLinea  = NombreObjeto(indiceNivel,"L");
   const string nombreFlecha = NombreObjeto(indiceNivel,"F");

//--- CONTROL: si el usuario no quiere ver los niveles rotos, se borran
   if(nivel.roto && !m_mostrarRotos)
     {
      ObjectDelete(0,nombreLinea);
      ObjectDelete(0,nombreFlecha);
      return;
     }

   const bool     esMaximo      = (nivel.tipo == NIVEL_MAXIMO);
   const color    colorLinea    = nivel.roto ? m_colorRoto : (esMaximo ? m_colorMaximo : m_colorMinimo);
//--- Una línea de tendencia necesita 2 puntos. Si está activa, el segundo
//--- punto solo marca la dirección (luego se prolonga con RAY_RIGHT).
   const datetime tiempoFinLinea = nivel.roto ? nivel.tiempoRuptura
                                              : nivel.tiempoFractal + PeriodSeconds(m_temporalidadNiveles);

//--- LÍNEA DEL NIVEL --------------------------------------------------
//--- ObjectFind devuelve < 0 si el objeto no existe: entonces se crea.
//--- Si ya existe, se mueven sus puntos (así no se duplica).
   if(ObjectFind(0,nombreLinea) < 0)
      ObjectCreate(0,nombreLinea,OBJ_TREND,0,nivel.tiempoFractal,nivel.precio,tiempoFinLinea,nivel.precio);
   else
     {
      ObjectMove(0,nombreLinea,0,nivel.tiempoFractal,nivel.precio);   // punto 0 (inicio)
      ObjectMove(0,nombreLinea,1,tiempoFinLinea,nivel.precio);        // punto 1 (fin)
     }
   ObjectSetInteger(0,nombreLinea,OBJPROP_COLOR,colorLinea);
   ObjectSetInteger(0,nombreLinea,OBJPROP_STYLE,nivel.roto ? STYLE_DOT : STYLE_SOLID);
   ObjectSetInteger(0,nombreLinea,OBJPROP_WIDTH,nivel.roto ? 1 : 2);
   ObjectSetInteger(0,nombreLinea,OBJPROP_RAY_RIGHT,!nivel.roto);   // Prolongar hacia la derecha
   ObjectSetInteger(0,nombreLinea,OBJPROP_BACK,true);               // Dibujar detrás de las velas
   ObjectSetInteger(0,nombreLinea,OBJPROP_SELECTABLE,false);        // No se puede seleccionar con el ratón
   ObjectSetInteger(0,nombreLinea,OBJPROP_HIDDEN,true);             // Oculto en la lista de objetos (Ctrl+B)

//--- Tooltip: texto que aparece al pasar el ratón.
//--- StringFormat funciona como printf: %s se sustituye por un texto.
//--- DoubleToString(precio, dígitos) convierte un número a texto con N decimales.
//--- SYMBOL_DIGITS = decimales del símbolo. SymbolInfoInteger devuelve long,
//--- por eso se convierte a int con (int).
   const int digitosSimbolo = (int)SymbolInfoInteger(m_simbolo,SYMBOL_DIGITS);
   ObjectSetString(0,nombreLinea,OBJPROP_TOOLTIP,
                   StringFormat("%s %s | %s | %s",
                                esMaximo ? "Máximo" : "Mínimo",
                                DoubleToString(nivel.precio,digitosSimbolo),
                                TimeToString(nivel.tiempoFractal,TIME_DATE | TIME_MINUTES),
                                nivel.roto ? "roto " + TimeToString(nivel.tiempoRuptura,TIME_DATE | TIME_MINUTES)
                                           : "activo"));
//--- TIME_DATE | TIME_MINUTES: el operador | (O a nivel de bits) combina
//--- dos opciones de formato: fecha + horas:minutos.

//--- FLECHA EN LA VELA CENTRAL ----------------------------------------
//--- OBJ_ARROW usa la fuente Wingdings: 217 = flecha arriba, 218 = abajo
//--- (los mismos códigos que el indicador Fractals de MT5).
   if(ObjectFind(0,nombreFlecha) < 0)
      ObjectCreate(0,nombreFlecha,OBJ_ARROW,0,nivel.tiempoFractal,nivel.precio);
   ObjectSetInteger(0,nombreFlecha,OBJPROP_ARROWCODE,esMaximo ? 217 : 218);
//--- ANCHOR: qué punto de la flecha se ancla al precio, para que quede
//--- por encima del máximo o por debajo del mínimo sin taparlo.
   ObjectSetInteger(0,nombreFlecha,OBJPROP_ANCHOR,esMaximo ? ANCHOR_BOTTOM : ANCHOR_TOP);
   ObjectSetInteger(0,nombreFlecha,OBJPROP_COLOR,colorLinea);
   ObjectSetInteger(0,nombreFlecha,OBJPROP_WIDTH,1);
   ObjectSetInteger(0,nombreFlecha,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,nombreFlecha,OBJPROP_HIDDEN,true);
  }

//====================================================================
// SECCIÓN 11: CONSULTAS Y LIMPIEZA
//====================================================================

//+------------------------------------------------------------------+
//| Copia un nivel en "nivel" (parámetro de salida, por eso lleva &).|
//| Devuelve false si el índice no existe.                           |
//| Se devuelve una COPIA para que nadie de fuera modifique la lista.|
//+------------------------------------------------------------------+
bool CFractales::ObtenerNivel(const int indiceNivel,SNivel &nivel) const
  {
//--- CONTROL: índice dentro de rango (evita el error "array out of range")
   if(indiceNivel < 0 || indiceNivel >= ArraySize(m_niveles))
      return(false);
   nivel = m_niveles[indiceNivel];
   return(true);
  }

//+------------------------------------------------------------------+
//| Copia en "indices" los niveles rotos en la última actualización. |
//+------------------------------------------------------------------+
int CFractales::ObtenerRupturasRecientes(int &indices[]) const
  {
   ArrayFree(indices);
   ArrayCopy(indices,m_indicesRotosRecientes);   // ArrayCopy(destino, origen)
   return(ArraySize(indices));
  }

//+------------------------------------------------------------------+
//| Borra todos los objetos dibujados y vacía la lista.              |
//+------------------------------------------------------------------+
void CFractales::Limpiar()
  {
//--- ObjectsDeleteAll(gráfica, prefijo) borra todos los objetos cuyo
//--- nombre empieza con ese prefijo. Por eso todos llevan el mismo prefijo.
   ObjectsDeleteAll(0,m_prefijoObjetos);
   ArrayFree(m_niveles);
   ArrayFree(m_indicesRotosRecientes);
   m_aperturaUltimaVelaNiveles = 0;
   m_aperturaUltimaVelaRuptura = 0;
  }

#endif // ACCEL_FRACTALES_MQH
//+------------------------------------------------------------------+
