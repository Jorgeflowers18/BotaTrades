//+------------------------------------------------------------------+
//|                                                    Fractales.mqh |
//|                 Estrategia Accel - Niveles de liquidez (fractales)|
//+------------------------------------------------------------------+
//| Detecta fractales configurables (N velas a la izquierda y M a la |
//| derecha) en una temporalidad, guarda cada nivel en una lista     |
//| para no perderlo aunque salga de la ventana de análisis, detecta |
//| cuándo el precio lo rompe y lo dibuja en la gráfica.             |
//+------------------------------------------------------------------+
#ifndef ACCEL_FRACTALES_MQH
#define ACCEL_FRACTALES_MQH

//--- Tipo de nivel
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

//--- Un nivel de liquidez
struct SNivel
  {
   ENUM_TIPO_NIVEL   tipo;
   double            precio;          // High (máximo) o Low (mínimo) de la vela central
   datetime          tiempo;          // Apertura de la vela central del fractal
   bool              roto;            // true cuando la línea ya fue rota
   datetime          tiempoRuptura;   // Momento de la ruptura
  };

//+------------------------------------------------------------------+
//| Detector de fractales / niveles de liquidez                      |
//+------------------------------------------------------------------+
class CFractales
  {
private:
   string            m_simbolo;
   ENUM_TIMEFRAMES   m_tf;
   int               m_izq;              // Velas a la izquierda (más antiguas)
   int               m_der;              // Velas a la derecha (más recientes, confirman)
   int               m_historial;        // Velas hacia atrás donde se buscan fractales
   string            m_prefijo;          // Prefijo de los objetos gráficos
   color             m_colorMax;
   color             m_colorMin;
   color             m_colorRoto;
   bool              m_mostrarRotos;

   //--- Ruptura
   ENUM_MODO_RUPTURA m_modo;
   ENUM_TIMEFRAMES   m_tfConf;           // Temporalidad de la vela de cierre (modo cierre)
   double            m_distMin;          // Distancia mínima más allá de la línea (en precio)

   SNivel            m_niveles[];
   int               m_nuevasRupturas[]; // Índices rotos en la última llamada a Actualizar()
   datetime          m_ultimaVela;       // Apertura de la última vela de m_tf procesada
   datetime          m_ultimaVelaConf;   // Apertura de la última vela de m_tfConf procesada

   bool              EsMaximo(const MqlRates &r[],const int i) const;
   bool              EsMinimo(const MqlRates &r[],const int i) const;
   bool              Existe(const ENUM_TIPO_NIVEL tipo,const datetime t) const;
   int               Agregar(const ENUM_TIPO_NIVEL tipo,const double precio,const datetime t);
   bool              Supera(const int idx,const double alto,const double bajo) const;
   void              Marcar(const int idx,const datetime t);
   void              RupturaHistorica(const int idx);
   int               Escanear();
   bool              RevisarRupturas();
   void              Dibujar(const int idx);
   string            NombreObjeto(const int idx,const string sufijo) const;

public:
                     CFractales();
                    ~CFractales() {}

   void              Configurar(const string simbolo,const ENUM_TIMEFRAMES tf,
                                const int velasIzq,const int velasDer,const int historial,
                                const string prefijo,const color colorMax,const color colorMin,
                                const color colorRoto,const bool mostrarRotos);
   void              ConfigurarRuptura(const ENUM_MODO_RUPTURA modo,const ENUM_TIMEFRAMES tfConf,
                                       const double distMin);
   bool              Actualizar();
   void              Limpiar();

   int               Total() const { return ArraySize(m_niveles); }
   bool              Nivel(const int idx,SNivel &nivel) const;
   int               NuevasRupturas(int &indices[]) const;
   ENUM_MODO_RUPTURA Modo() const { return m_modo; }
   ENUM_TIMEFRAMES   TFConfirmacion() const { return m_tfConf; }
  };

//+------------------------------------------------------------------+
CFractales::CFractales() : m_simbolo(""),
                           m_tf(PERIOD_H1),
                           m_izq(5),
                           m_der(5),
                           m_historial(100),
                           m_prefijo("ACCEL_"),
                           m_colorMax(clrTomato),
                           m_colorMin(clrDodgerBlue),
                           m_colorRoto(clrGray),
                           m_mostrarRotos(true),
                           m_modo(RUPTURA_CIERRE),
                           m_tfConf(PERIOD_M5),
                           m_distMin(0.0),
                           m_ultimaVela(0),
                           m_ultimaVelaConf(0)
  {
  }

//+------------------------------------------------------------------+
void CFractales::Configurar(const string simbolo,const ENUM_TIMEFRAMES tf,
                            const int velasIzq,const int velasDer,const int historial,
                            const string prefijo,const color colorMax,const color colorMin,
                            const color colorRoto,const bool mostrarRotos)
  {
   m_simbolo      = simbolo;
   m_tf           = tf;
   m_izq          = velasIzq;
   m_der          = velasDer;
   m_historial    = historial;
   m_prefijo      = prefijo;
   m_colorMax     = colorMax;
   m_colorMin     = colorMin;
   m_colorRoto    = colorRoto;
   m_mostrarRotos = mostrarRotos;
   m_ultimaVela     = 0;
   m_ultimaVelaConf = 0;
   ArrayFree(m_niveles);
   ArrayFree(m_nuevasRupturas);
  }

//+------------------------------------------------------------------+
void CFractales::ConfigurarRuptura(const ENUM_MODO_RUPTURA modo,const ENUM_TIMEFRAMES tfConf,
                                   const double distMin)
  {
   m_modo    = modo;
   m_tfConf  = tfConf;
   m_distMin = MathMax(distMin,0.0);
  }

//+------------------------------------------------------------------+
//| r[] está en modo serie: r[0] es la vela en formación.            |
//| Izquierda: estrictamente menor. Derecha: menor o igual.          |
//| Así, en un doble techo exacto solo cuenta el primer máximo.      |
//+------------------------------------------------------------------+
bool CFractales::EsMaximo(const MqlRates &r[],const int i) const
  {
   const double h = r[i].high;
   for(int j = 1; j <= m_izq; j++)
      if(r[i + j].high >= h)
         return(false);
   for(int j = 1; j <= m_der; j++)
      if(r[i - j].high > h)
         return(false);
   return(true);
  }

//+------------------------------------------------------------------+
bool CFractales::EsMinimo(const MqlRates &r[],const int i) const
  {
   const double l = r[i].low;
   for(int j = 1; j <= m_izq; j++)
      if(r[i + j].low <= l)
         return(false);
   for(int j = 1; j <= m_der; j++)
      if(r[i - j].low < l)
         return(false);
   return(true);
  }

//+------------------------------------------------------------------+
bool CFractales::Existe(const ENUM_TIPO_NIVEL tipo,const datetime t) const
  {
   const int total = ArraySize(m_niveles);
   for(int k = 0; k < total; k++)
      if(m_niveles[k].tipo == tipo && m_niveles[k].tiempo == t)
         return(true);
   return(false);
  }

//+------------------------------------------------------------------+
int CFractales::Agregar(const ENUM_TIPO_NIVEL tipo,const double precio,const datetime t)
  {
   const int idx = ArraySize(m_niveles);
   ArrayResize(m_niveles,idx + 1,50);
   m_niveles[idx].tipo          = tipo;
   m_niveles[idx].precio        = precio;
   m_niveles[idx].tiempo        = t;
   m_niveles[idx].roto          = false;
   m_niveles[idx].tiempoRuptura = 0;
   return(idx);
  }

//+------------------------------------------------------------------+
//| ¿El rango [bajo, alto] supera la línea más la distancia mínima?  |
//| En modo cierre se pasa el cierre como alto y como bajo.          |
//+------------------------------------------------------------------+
bool CFractales::Supera(const int idx,const double alto,const double bajo) const
  {
   if(m_niveles[idx].tipo == NIVEL_MAXIMO)
      return(alto > m_niveles[idx].precio + m_distMin);
   return(bajo < m_niveles[idx].precio - m_distMin);
  }

//+------------------------------------------------------------------+
void CFractales::Marcar(const int idx,const datetime t)
  {
   m_niveles[idx].roto          = true;
   m_niveles[idx].tiempoRuptura = t;
   Dibujar(idx);
  }

//+------------------------------------------------------------------+
//| Al detectar un nivel nuevo, revisa si ya fue roto en el pasado.  |
//| Estas rupturas NO generan setup: solo se dibujan.                |
//+------------------------------------------------------------------+
void CFractales::RupturaHistorica(const int idx)
  {
   const ENUM_TIMEFRAMES tf    = (m_modo == RUPTURA_CIERRE) ? m_tfConf : m_tf;
   const datetime        desde = m_niveles[idx].tiempo + PeriodSeconds(m_tf); // tras la vela central
   const datetime        actual = iTime(m_simbolo,tf,0);

   MqlRates r[];                          // orden cronológico (no serie)
   const int n = CopyRates(m_simbolo,tf,desde,TimeCurrent(),r);
   for(int k = 0; k < n; k++)
     {
      if(m_modo == RUPTURA_CIERRE)
        {
         if(r[k].time >= actual)
            break;                        // vela en formación: aún no cerró
         if(Supera(idx,r[k].close,r[k].close))
           {
            Marcar(idx,r[k].time + PeriodSeconds(tf));
            return;
           }
        }
      else
         if(Supera(idx,r[k].high,r[k].low))
           {
            Marcar(idx,r[k].time);
            return;
           }
     }
  }

//+------------------------------------------------------------------+
//| Busca fractales en la ventana de historial.                      |
//| Devuelve -1 si los datos aún no están listos, o el número de     |
//| niveles nuevos encontrados.                                      |
//+------------------------------------------------------------------+
int CFractales::Escanear()
  {
   MqlRates r[];
   ArraySetAsSeries(r,true);
   const int necesarias = m_historial + m_izq + 1;
   const int copiadas   = CopyRates(m_simbolo,m_tf,0,necesarias,r);
   if(copiadas < m_izq + m_der + 2)
      return(-1);

//--- i = desplazamiento de la vela central.
//--- La vela 0 está en formación: para que las m_der velas de la derecha
//--- estén cerradas, el centro debe estar en i >= m_der + 1.
   const int iMasAntigua = copiadas - 1 - m_izq;
   int nuevos = 0;
   for(int i = iMasAntigua; i >= m_der + 1; i--)
     {
      if(EsMaximo(r,i) && !Existe(NIVEL_MAXIMO,r[i].time))
        {
         const int idx = Agregar(NIVEL_MAXIMO,r[i].high,r[i].time);
         Dibujar(idx);
         RupturaHistorica(idx);
         nuevos++;
        }
      if(EsMinimo(r,i) && !Existe(NIVEL_MINIMO,r[i].time))
        {
         const int idx = Agregar(NIVEL_MINIMO,r[i].low,r[i].time);
         Dibujar(idx);
         RupturaHistorica(idx);
         nuevos++;
        }
     }
   return(nuevos);
  }

//+------------------------------------------------------------------+
//| Rupturas en tiempo real.                                         |
//|  - Mecha:  en cada tick, el Bid supera la línea.                 |
//|  - Cierre: al abrir una vela nueva de m_tfConf, la vela recién   |
//|            cerrada cerró más allá de la línea.                   |
//+------------------------------------------------------------------+
bool CFractales::RevisarRupturas()
  {
   double   alto, bajo;
   datetime t;

   if(m_modo == RUPTURA_MECHA)
     {
      const double bid = SymbolInfoDouble(m_simbolo,SYMBOL_BID);
      if(bid <= 0.0)
         return(false);
      alto = bid;
      bajo = bid;
      t    = TimeCurrent();
     }
   else
     {
      const datetime t0 = iTime(m_simbolo,m_tfConf,0);
      if(t0 == 0 || t0 == m_ultimaVelaConf)
         return(false);
      const double cierre = iClose(m_simbolo,m_tfConf,1);
      if(cierre <= 0.0)
         return(false);
      m_ultimaVelaConf = t0;
      alto = cierre;
      bajo = cierre;
      t    = t0;                          // momento del cierre
     }

   bool cambios = false;
   const int total = ArraySize(m_niveles);
   for(int k = 0; k < total; k++)
     {
      if(m_niveles[k].roto || !Supera(k,alto,bajo))
         continue;
      Marcar(k,t);
      const int n = ArraySize(m_nuevasRupturas);
      ArrayResize(m_nuevasRupturas,n + 1);
      m_nuevasRupturas[n] = k;
      cambios = true;
     }
   return(cambios);
  }

//+------------------------------------------------------------------+
//| Punto de entrada: llamar en OnTick (y OnTimer).                  |
//| Devuelve true si hubo cambios en el dibujo.                      |
//+------------------------------------------------------------------+
bool CFractales::Actualizar()
  {
   ArrayResize(m_nuevasRupturas,0);

   const datetime t0 = iTime(m_simbolo,m_tf,0);
   if(t0 == 0)
      return(false);                 // Datos de la temporalidad aún no cargados

   bool cambios = false;
   if(t0 != m_ultimaVela)            // Nueva vela en la temporalidad de los niveles
     {
      const int nuevos = Escanear();
      if(nuevos < 0)
         return(false);              // Reintentar en la próxima llamada
      m_ultimaVela = t0;
      cambios = (nuevos > 0);
     }

   if(RevisarRupturas())
      cambios = true;
   return(cambios);
  }

//+------------------------------------------------------------------+
int CFractales::NuevasRupturas(int &indices[]) const
  {
   ArrayFree(indices);
   ArrayCopy(indices,m_nuevasRupturas);
   return(ArraySize(indices));
  }

//+------------------------------------------------------------------+
string CFractales::NombreObjeto(const int idx,const string sufijo) const
  {
   const string tipo = (m_niveles[idx].tipo == NIVEL_MAXIMO) ? "MAX_" : "MIN_";
   return(m_prefijo + tipo + IntegerToString((long)m_niveles[idx].tiempo) + "_" + sufijo);
  }

//+------------------------------------------------------------------+
//| Línea horizontal desde el fractal:                               |
//|  - activa: sólida, se extiende hacia la derecha                  |
//|  - rota:   punteada y gris, termina donde fue rota               |
//+------------------------------------------------------------------+
void CFractales::Dibujar(const int idx)
  {
   SNivel n = m_niveles[idx];
   const string linea  = NombreObjeto(idx,"L");
   const string flecha = NombreObjeto(idx,"F");

   if(n.roto && !m_mostrarRotos)
     {
      ObjectDelete(0,linea);
      ObjectDelete(0,flecha);
      return;
     }

   const bool     esMax = (n.tipo == NIVEL_MAXIMO);
   const color    clr   = n.roto ? m_colorRoto : (esMax ? m_colorMax : m_colorMin);
   const datetime fin   = n.roto ? n.tiempoRuptura : n.tiempo + PeriodSeconds(m_tf);

//--- Línea del nivel
   if(ObjectFind(0,linea) < 0)
      ObjectCreate(0,linea,OBJ_TREND,0,n.tiempo,n.precio,fin,n.precio);
   else
     {
      ObjectMove(0,linea,0,n.tiempo,n.precio);
      ObjectMove(0,linea,1,fin,n.precio);
     }
   ObjectSetInteger(0,linea,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,linea,OBJPROP_STYLE,n.roto ? STYLE_DOT : STYLE_SOLID);
   ObjectSetInteger(0,linea,OBJPROP_WIDTH,n.roto ? 1 : 2);
   ObjectSetInteger(0,linea,OBJPROP_RAY_RIGHT,!n.roto);
   ObjectSetInteger(0,linea,OBJPROP_BACK,true);
   ObjectSetInteger(0,linea,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,linea,OBJPROP_HIDDEN,true);
   ObjectSetString(0,linea,OBJPROP_TOOLTIP,
                   StringFormat("%s %s | %s | %s",
                                esMax ? "Máximo" : "Mínimo",
                                DoubleToString(n.precio,(int)SymbolInfoInteger(m_simbolo,SYMBOL_DIGITS)),
                                TimeToString(n.tiempo,TIME_DATE | TIME_MINUTES),
                                n.roto ? "roto " + TimeToString(n.tiempoRuptura,TIME_DATE | TIME_MINUTES)
                                       : "activo"));

//--- Flecha en la vela central (mismos códigos que el indicador Fractals de MT5)
   if(ObjectFind(0,flecha) < 0)
      ObjectCreate(0,flecha,OBJ_ARROW,0,n.tiempo,n.precio);
   ObjectSetInteger(0,flecha,OBJPROP_ARROWCODE,esMax ? 217 : 218);
   ObjectSetInteger(0,flecha,OBJPROP_ANCHOR,esMax ? ANCHOR_BOTTOM : ANCHOR_TOP);
   ObjectSetInteger(0,flecha,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,flecha,OBJPROP_WIDTH,1);
   ObjectSetInteger(0,flecha,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,flecha,OBJPROP_HIDDEN,true);
  }

//+------------------------------------------------------------------+
bool CFractales::Nivel(const int idx,SNivel &nivel) const
  {
   if(idx < 0 || idx >= ArraySize(m_niveles))
      return(false);
   nivel = m_niveles[idx];
   return(true);
  }

//+------------------------------------------------------------------+
void CFractales::Limpiar()
  {
   ObjectsDeleteAll(0,m_prefijo);
   ArrayFree(m_niveles);
   ArrayFree(m_nuevasRupturas);
   m_ultimaVela     = 0;
   m_ultimaVelaConf = 0;
  }

#endif // ACCEL_FRACTALES_MQH
//+------------------------------------------------------------------+
