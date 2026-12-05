//+------------------------------------------------------------------+
//|                                                    Fractales.mqh |
//|                 Estrategia Accel - Niveles de liquidez (fractales)|
//+------------------------------------------------------------------+
//| Detecta fractales configurables (N velas a la izquierda y M a la |
//| derecha) en una temporalidad, guarda cada nivel en una lista     |
//| para no perderlo aunque salga de la ventana de análisis, detecta |
//| cuándo el precio lo barre y lo dibuja en la gráfica.             |
//+------------------------------------------------------------------+
#ifndef ACCEL_FRACTALES_MQH
#define ACCEL_FRACTALES_MQH

//--- Tipo de nivel
enum ENUM_TIPO_NIVEL
  {
   NIVEL_MAXIMO =  1,   // Fractal de máximo (liquidez por encima)
   NIVEL_MINIMO = -1    // Fractal de mínimo (liquidez por debajo)
  };

//--- Un nivel de liquidez
struct SNivel
  {
   ENUM_TIPO_NIVEL   tipo;
   double            precio;          // High (máximo) o Low (mínimo) de la vela central
   datetime          tiempo;          // Apertura de la vela central del fractal
   bool              barrido;         // true cuando el precio ya superó el nivel
   datetime          tiempoBarrido;   // Momento del barrido (en histórico: apertura de la vela que lo barrió)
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
   color             m_colorBarrido;
   bool              m_mostrarBarridos;

   SNivel            m_niveles[];
   datetime          m_ultimaVela;       // Apertura de la última vela de m_tf procesada

   bool              EsMaximo(const MqlRates &r[],const int i) const;
   bool              EsMinimo(const MqlRates &r[],const int i) const;
   bool              Existe(const ENUM_TIPO_NIVEL tipo,const datetime t) const;
   int               Agregar(const ENUM_TIPO_NIVEL tipo,const double precio,const datetime t);
   void              BarridoHistorico(const int idx,const MqlRates &r[],const int centro);
   int               Escanear();
   bool              RevisarBarridos();
   void              Dibujar(const int idx);
   string            NombreObjeto(const int idx,const string sufijo) const;

public:
                     CFractales();
                    ~CFractales() {}

   void              Configurar(const string simbolo,const ENUM_TIMEFRAMES tf,
                                const int velasIzq,const int velasDer,const int historial,
                                const string prefijo,const color colorMax,const color colorMin,
                                const color colorBarrido,const bool mostrarBarridos);
   bool              Actualizar();
   void              Limpiar();

   int               Total() const { return ArraySize(m_niveles); }
   bool              Nivel(const int idx,SNivel &nivel) const;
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
                           m_colorBarrido(clrGray),
                           m_mostrarBarridos(true),
                           m_ultimaVela(0)
  {
  }

//+------------------------------------------------------------------+
void CFractales::Configurar(const string simbolo,const ENUM_TIMEFRAMES tf,
                            const int velasIzq,const int velasDer,const int historial,
                            const string prefijo,const color colorMax,const color colorMin,
                            const color colorBarrido,const bool mostrarBarridos)
  {
   m_simbolo         = simbolo;
   m_tf              = tf;
   m_izq             = velasIzq;
   m_der             = velasDer;
   m_historial       = historial;
   m_prefijo         = prefijo;
   m_colorMax        = colorMax;
   m_colorMin        = colorMin;
   m_colorBarrido    = colorBarrido;
   m_mostrarBarridos = mostrarBarridos;
   m_ultimaVela      = 0;
   ArrayFree(m_niveles);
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
   m_niveles[idx].barrido       = false;
   m_niveles[idx].tiempoBarrido = 0;
   return(idx);
  }

//+------------------------------------------------------------------+
//| Revisa las velas posteriores al fractal (incluida la vela 0)     |
//| por si el nivel ya fue barrido antes de detectarlo.              |
//+------------------------------------------------------------------+
void CFractales::BarridoHistorico(const int idx,const MqlRates &r[],const int centro)
  {
   const double precio = m_niveles[idx].precio;
   for(int k = centro - 1; k >= 0; k--)
     {
      const bool barre = (m_niveles[idx].tipo == NIVEL_MAXIMO) ? (r[k].high > precio)
                                                                 : (r[k].low < precio);
      if(barre)
        {
         m_niveles[idx].barrido       = true;
         m_niveles[idx].tiempoBarrido = r[k].time;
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
         BarridoHistorico(idx,r,i);
         Dibujar(idx);
         nuevos++;
        }
      if(EsMinimo(r,i) && !Existe(NIVEL_MINIMO,r[i].time))
        {
         const int idx = Agregar(NIVEL_MINIMO,r[i].low,r[i].time);
         BarridoHistorico(idx,r,i);
         Dibujar(idx);
         nuevos++;
        }
     }
   return(nuevos);
  }

//+------------------------------------------------------------------+
//| En cada tick: ¿el precio superó algún nivel activo?              |
//| Por ahora "barrido" = la mecha supera el nivel (provisional,     |
//| falta definir la regla exacta de ruptura de la estrategia).      |
//+------------------------------------------------------------------+
bool CFractales::RevisarBarridos()
  {
   const double alto = iHigh(m_simbolo,m_tf,0);
   const double bajo = iLow(m_simbolo,m_tf,0);
   if(alto <= 0.0 || bajo <= 0.0)
      return(false);

   bool cambios = false;
   const int total = ArraySize(m_niveles);
   for(int k = 0; k < total; k++)
     {
      if(m_niveles[k].barrido)
         continue;
      const bool barre = (m_niveles[k].tipo == NIVEL_MAXIMO) ? (alto > m_niveles[k].precio)
                                                               : (bajo < m_niveles[k].precio);
      if(barre)
        {
         m_niveles[k].barrido       = true;
         m_niveles[k].tiempoBarrido = TimeCurrent();
         Dibujar(k);
         cambios = true;
        }
     }
   return(cambios);
  }

//+------------------------------------------------------------------+
//| Punto de entrada: llamar en OnTick (y OnTimer).                  |
//| Devuelve true si hubo cambios en el dibujo.                      |
//+------------------------------------------------------------------+
bool CFractales::Actualizar()
  {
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

   if(RevisarBarridos())
      cambios = true;
   return(cambios);
  }

//+------------------------------------------------------------------+
string CFractales::NombreObjeto(const int idx,const string sufijo) const
  {
   const string tipo = (m_niveles[idx].tipo == NIVEL_MAXIMO) ? "MAX_" : "MIN_";
   return(m_prefijo + tipo + IntegerToString((long)m_niveles[idx].tiempo) + "_" + sufijo);
  }

//+------------------------------------------------------------------+
//| Línea horizontal desde el fractal:                               |
//|  - activa:  sólida, se extiende hacia la derecha                 |
//|  - barrida: punteada y gris, termina donde fue barrida           |
//+------------------------------------------------------------------+
void CFractales::Dibujar(const int idx)
  {
   SNivel n = m_niveles[idx];
   const string linea  = NombreObjeto(idx,"L");
   const string flecha = NombreObjeto(idx,"F");

   if(n.barrido && !m_mostrarBarridos)
     {
      ObjectDelete(0,linea);
      ObjectDelete(0,flecha);
      return;
     }

   const bool     esMax = (n.tipo == NIVEL_MAXIMO);
   const color    clr   = n.barrido ? m_colorBarrido : (esMax ? m_colorMax : m_colorMin);
   const datetime fin   = n.barrido ? n.tiempoBarrido : n.tiempo + PeriodSeconds(m_tf);

//--- Línea del nivel
   if(ObjectFind(0,linea) < 0)
      ObjectCreate(0,linea,OBJ_TREND,0,n.tiempo,n.precio,fin,n.precio);
   else
     {
      ObjectMove(0,linea,0,n.tiempo,n.precio);
      ObjectMove(0,linea,1,fin,n.precio);
     }
   ObjectSetInteger(0,linea,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,linea,OBJPROP_STYLE,n.barrido ? STYLE_DOT : STYLE_SOLID);
   ObjectSetInteger(0,linea,OBJPROP_WIDTH,n.barrido ? 1 : 2);
   ObjectSetInteger(0,linea,OBJPROP_RAY_RIGHT,!n.barrido);
   ObjectSetInteger(0,linea,OBJPROP_BACK,true);
   ObjectSetInteger(0,linea,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,linea,OBJPROP_HIDDEN,true);
   ObjectSetString(0,linea,OBJPROP_TOOLTIP,
                   StringFormat("%s %s | %s | %s",
                                esMax ? "Máximo" : "Mínimo",
                                DoubleToString(n.precio,(int)SymbolInfoInteger(m_simbolo,SYMBOL_DIGITS)),
                                TimeToString(n.tiempo,TIME_DATE | TIME_MINUTES),
                                n.barrido ? "barrido " + TimeToString(n.tiempoBarrido,TIME_DATE | TIME_MINUTES)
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
   m_ultimaVela = 0;
  }

#endif // ACCEL_FRACTALES_MQH
//+------------------------------------------------------------------+
