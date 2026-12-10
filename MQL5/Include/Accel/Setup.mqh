//+------------------------------------------------------------------+
//|                                                        Setup.mqh |
//|                      Estrategia Accel - Máquina de estados       |
//+------------------------------------------------------------------+
//| Fase 2: ruptura de una línea de liquidez => permiso de trading.  |
//|  - Ruptura de un máximo  => se buscará VENTA.                    |
//|  - Ruptura de un mínimo  => se buscará COMPRA.                   |
//| Fase 3: rechazo en M5.                                           |
//|  - Dentro de una ventana de N velas de M5 tras la ruptura, una   |
//|    vela en contra (bajista en venta) vuelve por dentro de la     |
//|    línea => rechazo activo (no hace falta que cierre dentro).    |
//|  - Si esa vela CIERRA por fuera de la línea => rechazo fallido   |
//|    y se vuelve a esperar otro dentro de la ventana.              |
//| El permiso se cancela si:                                        |
//|  - pasan N velas de M5 sin rechazo,                              |
//|  - el precio se aleja demasiado de la línea (ruptura real),      |
//|  - el precio toca otra línea activa (reinicio),                  |
//|  - se rompe otra línea (el setup pasa a la nueva).               |
//+------------------------------------------------------------------+
#ifndef ACCEL_SETUP_MQH
#define ACCEL_SETUP_MQH

#include "Fractales.mqh"

enum ENUM_ESTADO_SETUP
  {
   SETUP_ESPERANDO_RUPTURA = 0,   // Sin permiso: esperando ruptura
   SETUP_ESPERANDO_RECHAZO = 1,   // Línea rota: esperando la vela de vuelta
   SETUP_RECHAZO           = 2    // Vela de rechazo activa (en curso o confirmada)
  };

enum ENUM_DIRECCION
  {
   DIR_NINGUNA =  0,
   DIR_COMPRA  =  1,
   DIR_VENTA   = -1
  };

//+------------------------------------------------------------------+
class CSetupAccel
  {
private:
   string            m_simbolo;
   string            m_prefijo;
   double            m_distMax;          // Distancia máxima tras la línea (0 = sin límite)
   ENUM_TIMEFRAMES   m_tfRechazo;        // Temporalidad de la vela de rechazo (M5)
   int               m_velasVentana;     // Velas máximas para el rechazo (0 = sin límite)
   color             m_colorActivo;
   color             m_colorFin;

   //--- Estado del setup
   ENUM_ESTADO_SETUP m_estado;
   ENUM_DIRECCION    m_dir;
   int               m_idxNivel;         // Índice de la línea rota en CFractales
   SNivel            m_nivel;            // Copia de la línea rota
   datetime          m_tiempoRuptura;
   double            m_extremo;          // Precio más alejado alcanzado tras la línea

   //--- Rechazo
   datetime          m_inicioVentana;    // Apertura de la vela de M5 que contiene la ruptura (vela 1)
   datetime          m_ultimaVelaRech;   // Apertura de la última vela de M5 procesada
   int               m_numVelaActual;    // Número de la vela de M5 en curso dentro de la ventana
   datetime          m_velaRechazo;      // Apertura de la vela de rechazo
   bool              m_rechazoConfirmado;// La vela de rechazo cerró sin salir de la línea
   int               m_intentos;         // Intentos de rechazo en este setup

   void              Activar(CFractales &niveles,const int idx);
   void              Cancelar(const string motivo);
   bool              RevisarVelaCerrada();
   bool              DetectarRechazo(const double bid);
   void              RechazoFallido(const datetime vela);
   void              DibujarFlechaRechazo(const color clr);
   void              ActualizarTexto(const string extra,const color clr);
   string            Nombre(const string sufijo) const;
   string            TextoBase() const;
   string            TextoEtapa() const;
   string            TFTexto(const ENUM_TIMEFRAMES tf) const { return StringSubstr(EnumToString(tf),7); }

public:
                     CSetupAccel();
                    ~CSetupAccel() {}

   void              Configurar(const string simbolo,const string prefijo,const double distMax,
                                const ENUM_TIMEFRAMES tfRechazo,const int velasVentana,
                                const color colorActivo,const color colorFin);
   bool              Procesar(CFractales &niveles);
   void              Limpiar();
   string            Estado() const;

   //--- Para las siguientes fases
   ENUM_ESTADO_SETUP EstadoSetup() const       { return m_estado; }
   bool              PermisoActivo() const     { return m_estado != SETUP_ESPERANDO_RUPTURA; }
   bool              RechazoActivo() const     { return m_estado == SETUP_RECHAZO; }
   bool              RechazoConfirmado() const { return m_estado == SETUP_RECHAZO && m_rechazoConfirmado; }
   ENUM_DIRECCION    Direccion() const         { return m_dir; }
   double            PrecioLinea() const       { return m_nivel.precio; }
   datetime          TiempoRuptura() const     { return m_tiempoRuptura; }
   datetime          VelaRechazo() const       { return m_velaRechazo; }
   double            Extremo() const           { return m_extremo; }
  };

//+------------------------------------------------------------------+
CSetupAccel::CSetupAccel() : m_simbolo(""),
                             m_prefijo("ACCEL_SET_"),
                             m_distMax(0.0),
                             m_tfRechazo(PERIOD_M5),
                             m_velasVentana(5),
                             m_colorActivo(clrGold),
                             m_colorFin(clrDarkGray),
                             m_estado(SETUP_ESPERANDO_RUPTURA),
                             m_dir(DIR_NINGUNA),
                             m_idxNivel(-1),
                             m_tiempoRuptura(0),
                             m_extremo(0.0),
                             m_inicioVentana(0),
                             m_ultimaVelaRech(0),
                             m_numVelaActual(0),
                             m_velaRechazo(0),
                             m_rechazoConfirmado(false),
                             m_intentos(0)
  {
   ZeroMemory(m_nivel);
  }

//+------------------------------------------------------------------+
void CSetupAccel::Configurar(const string simbolo,const string prefijo,const double distMax,
                             const ENUM_TIMEFRAMES tfRechazo,const int velasVentana,
                             const color colorActivo,const color colorFin)
  {
   m_simbolo      = simbolo;
   m_prefijo      = prefijo;
   m_distMax      = MathMax(distMax,0.0);
   m_tfRechazo    = tfRechazo;
   m_velasVentana = MathMax(velasVentana,0);
   m_colorActivo  = colorActivo;
   m_colorFin     = colorFin;
   m_estado       = SETUP_ESPERANDO_RUPTURA;
   m_dir          = DIR_NINGUNA;
   m_idxNivel     = -1;
  }

//+------------------------------------------------------------------+
//| Llamar después de CFractales::Actualizar().                      |
//| Devuelve true si hubo cambios en el dibujo.                      |
//+------------------------------------------------------------------+
bool CSetupAccel::Procesar(CFractales &niveles)
  {
   bool cambios = false;

//--- 1) ¿Se rompió alguna línea en esta llamada?
   int rotos[];
   const int n = niveles.NuevasRupturas(rotos);
   if(n > 0)
     {
      //--- Si se rompen varias a la vez, se toma la más alejada
      int    elegido = -1;
      SNivel mejor;
      ZeroMemory(mejor);
      for(int i = 0; i < n; i++)
        {
         SNivel c;
         if(!niveles.Nivel(rotos[i],c))
            continue;
         const bool masLejos = (c.tipo == NIVEL_MAXIMO) ? (c.precio > mejor.precio)
                                                         : (c.precio < mejor.precio);
         if(elegido < 0 || (c.tipo == mejor.tipo && masLejos))
           {
            elegido = rotos[i];
            mejor   = c;
           }
        }
      if(elegido >= 0)
        {
         if(PermisoActivo())
            Cancelar("reinicio: se rompió otra línea");
         Activar(niveles,elegido);
         cambios = true;
        }
     }

   if(!PermisoActivo())
      return(cambios);

//--- 2) Seguimiento del precio tras la ruptura
   const double bid = SymbolInfoDouble(m_simbolo,SYMBOL_BID);
   if(bid <= 0.0)
      return(cambios);
   m_extremo = (m_dir == DIR_VENTA) ? MathMax(m_extremo,bid) : MathMin(m_extremo,bid);

//--- 3) Ruptura demasiado lejos => no es una barrida, es una ruptura real
   if(m_distMax > 0.0 && MathAbs(m_extremo - m_nivel.precio) > m_distMax)
     {
      Cancelar(StringFormat("invalidado: se alejó %.1f de la línea",MathAbs(m_extremo - m_nivel.precio)));
      return(true);
     }

//--- 4) El precio toca otra línea activa => reinicio
   const int total = niveles.Total();
   for(int k = 0; k < total; k++)
     {
      if(k == m_idxNivel)
         continue;
      SNivel o;
      if(!niveles.Nivel(k,o) || o.roto)
         continue;
      const bool toca = (o.tipo == NIVEL_MAXIMO) ? (bid >= o.precio) : (bid <= o.precio);
      if(toca)
        {
         Cancelar(StringFormat("reinicio: tocó otra línea (%s)",
                               DoubleToString(o.precio,(int)SymbolInfoInteger(m_simbolo,SYMBOL_DIGITS))));
         return(true);
        }
     }

//--- 5) Cierre de velas de M5: confirma/falla el rechazo y controla la ventana
   if(RevisarVelaCerrada())
      cambios = true;
   if(!PermisoActivo())
      return(true);

//--- 6) Vela de rechazo en curso
   if(m_estado == SETUP_ESPERANDO_RECHAZO && DetectarRechazo(bid))
      cambios = true;

   return(cambios);
  }

//+------------------------------------------------------------------+
//| Se ejecuta una vez por cada vela nueva de M5.                    |
//+------------------------------------------------------------------+
bool CSetupAccel::RevisarVelaCerrada()
  {
   const datetime t0 = iTime(m_simbolo,m_tfRechazo,0);
   if(t0 == 0 || t0 == m_ultimaVelaRech)
      return(false);
   m_ultimaVelaRech = t0;
   m_numVelaActual  = Bars(m_simbolo,m_tfRechazo,m_inicioVentana,t0);

   const datetime t1 = iTime(m_simbolo,m_tfRechazo,1);
   const double   c1 = iClose(m_simbolo,m_tfRechazo,1);
   if(t1 == 0 || c1 <= 0.0 || t1 < m_inicioVentana)
      return(false);

   bool cambios = false;
   const bool cierraFuera = (m_dir == DIR_VENTA) ? (c1 > m_nivel.precio) : (c1 < m_nivel.precio);

//--- La vela cerrada era la de rechazo (o una posterior)
   if(m_estado == SETUP_RECHAZO)
     {
      if(cierraFuera)
        {
         RechazoFallido(t1);
         cambios = true;
        }
      else
         if(!m_rechazoConfirmado && t1 == m_velaRechazo)
           {
            m_rechazoConfirmado = true;
            PrintFormat("Accel: rechazo %s CONFIRMADO (cierre %s dentro de la línea)",
                        TFTexto(m_tfRechazo),
                        DoubleToString(c1,(int)SymbolInfoInteger(m_simbolo,SYMBOL_DIGITS)));
            ActualizarTexto("",m_colorActivo);
            cambios = true;
           }
     }

//--- Ventana agotada sin rechazo
   if(m_estado == SETUP_ESPERANDO_RECHAZO && m_velasVentana > 0 && m_numVelaActual - 1 >= m_velasVentana)
     {
      Cancelar(StringFormat("sin rechazo en %d velas de %s",m_velasVentana,TFTexto(m_tfRechazo)));
      return(true);
     }

//--- Actualiza el contador de velas en el texto
   if(m_estado == SETUP_ESPERANDO_RECHAZO)
     {
      ActualizarTexto("",m_colorActivo);
      cambios = true;
     }
   return(cambios);
  }

//+------------------------------------------------------------------+
//| Vela de vuelta: en venta, el precio está por debajo de la línea  |
//| y por debajo de la apertura de la vela (vela bajista).           |
//| No hace falta que cierre dentro: solo que no cierre por fuera.   |
//+------------------------------------------------------------------+
bool CSetupAccel::DetectarRechazo(const double bid)
  {
   if(m_velasVentana > 0 && m_numVelaActual > m_velasVentana)
      return(false);

   const datetime t0 = iTime(m_simbolo,m_tfRechazo,0);
   const double   o0 = iOpen(m_simbolo,m_tfRechazo,0);
   if(t0 == 0 || o0 <= 0.0)
      return(false);

   const bool vuelve = (m_dir == DIR_VENTA) ? (bid < m_nivel.precio && bid < o0)
                                            : (bid > m_nivel.precio && bid > o0);
   if(!vuelve)
      return(false);

   m_estado            = SETUP_RECHAZO;
   m_velaRechazo       = t0;
   m_rechazoConfirmado = false;
   m_intentos++;

   PrintFormat("Accel: RECHAZO %s activo (vela %d de %s, precio %s %s la línea)",
               TFTexto(m_tfRechazo),m_numVelaActual,
               m_velasVentana > 0 ? IntegerToString(m_velasVentana) : "sin límite",
               DoubleToString(bid,(int)SymbolInfoInteger(m_simbolo,SYMBOL_DIGITS)),
               m_dir == DIR_VENTA ? "por debajo de" : "por encima de");
   DibujarFlechaRechazo(m_colorActivo);
   ActualizarTexto("",m_colorActivo);
   return(true);
  }

//+------------------------------------------------------------------+
void CSetupAccel::RechazoFallido(const datetime vela)
  {
   PrintFormat("Accel: rechazo fallido (la vela de %s cerró por %s de la línea)",
               TimeToString(vela,TIME_DATE | TIME_MINUTES),
               m_dir == DIR_VENTA ? "encima" : "debajo");
   DibujarFlechaRechazo(m_colorFin);
   m_estado            = SETUP_ESPERANDO_RECHAZO;
   m_rechazoConfirmado = false;
   ActualizarTexto("",m_colorActivo);
  }

//+------------------------------------------------------------------+
void CSetupAccel::Activar(CFractales &niveles,const int idx)
  {
   if(!niveles.Nivel(idx,m_nivel))
      return;
   m_idxNivel          = idx;
   m_estado            = SETUP_ESPERANDO_RECHAZO;
   m_dir               = (m_nivel.tipo == NIVEL_MAXIMO) ? DIR_VENTA : DIR_COMPRA;
   m_tiempoRuptura     = m_nivel.tiempoRuptura;
   m_velaRechazo       = 0;
   m_rechazoConfirmado = false;
   m_intentos          = 0;

//--- Ventana de rechazo: la vela 1 es la vela de M5 que contiene el momento de la ruptura
   const int shift = iBarShift(m_simbolo,m_tfRechazo,m_tiempoRuptura,false);
   m_inicioVentana  = (shift >= 0) ? iTime(m_simbolo,m_tfRechazo,shift) : m_tiempoRuptura;
   m_ultimaVelaRech = iTime(m_simbolo,m_tfRechazo,0);
   m_numVelaActual  = Bars(m_simbolo,m_tfRechazo,m_inicioVentana,m_ultimaVelaRech);

//--- Extremo inicial: en modo cierre, la mecha de la vela que confirmó
//--- pudo ir más lejos que el precio actual. Se revisa en M1.
   m_extremo = SymbolInfoDouble(m_simbolo,SYMBOL_BID);
   const datetime desde = (niveles.Modo() == RUPTURA_CIERRE)
                          ? m_tiempoRuptura - PeriodSeconds(niveles.TFConfirmacion())
                          : m_tiempoRuptura;
   if(desde < TimeCurrent())
     {
      double p[];
      const int c = (m_dir == DIR_VENTA) ? CopyHigh(m_simbolo,PERIOD_M1,desde,TimeCurrent(),p)
                                         : CopyLow(m_simbolo,PERIOD_M1,desde,TimeCurrent(),p);
      for(int i = 0; i < c; i++)
         m_extremo = (m_dir == DIR_VENTA) ? MathMax(m_extremo,p[i]) : MathMin(m_extremo,p[i]);
     }

   PrintFormat("Accel: RUPTURA de %s %s => permiso activo, se busca %s",
               m_nivel.tipo == NIVEL_MAXIMO ? "máximo" : "mínimo",
               DoubleToString(m_nivel.precio,(int)SymbolInfoInteger(m_simbolo,SYMBOL_DIGITS)),
               m_dir == DIR_VENTA ? "VENTA" : "COMPRA");

//--- Dibujo: la línea rota resaltada + zona de permiso hacia la derecha
   const string resalte = Nombre("RES");
   const string zona    = Nombre("ZONA");
   const string texto   = Nombre("TXT");

   ObjectCreate(0,resalte,OBJ_TREND,0,m_nivel.tiempo,m_nivel.precio,m_tiempoRuptura,m_nivel.precio);
   ObjectSetInteger(0,resalte,OBJPROP_COLOR,m_colorActivo);
   ObjectSetInteger(0,resalte,OBJPROP_WIDTH,3);
   ObjectSetInteger(0,resalte,OBJPROP_RAY_RIGHT,false);

   ObjectCreate(0,zona,OBJ_TREND,0,m_tiempoRuptura,m_nivel.precio,
                m_tiempoRuptura + PeriodSeconds(PERIOD_M1),m_nivel.precio);
   ObjectSetInteger(0,zona,OBJPROP_COLOR,m_colorActivo);
   ObjectSetInteger(0,zona,OBJPROP_STYLE,STYLE_DASH);
   ObjectSetInteger(0,zona,OBJPROP_WIDTH,1);
   ObjectSetInteger(0,zona,OBJPROP_RAY_RIGHT,true);

   ObjectCreate(0,texto,OBJ_TEXT,0,m_tiempoRuptura,m_nivel.precio);
   ObjectSetInteger(0,texto,OBJPROP_FONTSIZE,8);
   ObjectSetInteger(0,texto,OBJPROP_ANCHOR,m_dir == DIR_VENTA ? ANCHOR_LEFT_LOWER : ANCHOR_LEFT_UPPER);
   ActualizarTexto("",m_colorActivo);

   string objs[3];
   objs[0] = resalte;
   objs[1] = zona;
   objs[2] = texto;
   for(int i = 0; i < 3; i++)
     {
      ObjectSetInteger(0,objs[i],OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,objs[i],OBJPROP_HIDDEN,true);
     }
  }

//+------------------------------------------------------------------+
void CSetupAccel::Cancelar(const string motivo)
  {
   PrintFormat("Accel: permiso cancelado (%s)",motivo);

   const string resalte = Nombre("RES");
   const string zona    = Nombre("ZONA");

   ObjectSetInteger(0,resalte,OBJPROP_COLOR,m_colorFin);
   ObjectMove(0,zona,1,TimeCurrent(),m_nivel.precio);
   ObjectSetInteger(0,zona,OBJPROP_RAY_RIGHT,false);
   ObjectSetInteger(0,zona,OBJPROP_COLOR,m_colorFin);
   ActualizarTexto(motivo,m_colorFin);

   m_estado   = SETUP_ESPERANDO_RUPTURA;
   m_dir      = DIR_NINGUNA;
   m_idxNivel = -1;
  }

//+------------------------------------------------------------------+
//| Flecha sobre la línea en la vela de rechazo.                     |
//+------------------------------------------------------------------+
void CSetupAccel::DibujarFlechaRechazo(const color clr)
  {
   const string flecha = Nombre("RCH" + IntegerToString(m_intentos));
   if(ObjectFind(0,flecha) < 0)
     {
      ObjectCreate(0,flecha,OBJ_ARROW,0,m_velaRechazo,m_nivel.precio);
      ObjectSetInteger(0,flecha,OBJPROP_ARROWCODE,m_dir == DIR_VENTA ? 234 : 233);
      ObjectSetInteger(0,flecha,OBJPROP_ANCHOR,m_dir == DIR_VENTA ? ANCHOR_BOTTOM : ANCHOR_TOP);
      ObjectSetInteger(0,flecha,OBJPROP_WIDTH,2);
      ObjectSetInteger(0,flecha,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,flecha,OBJPROP_HIDDEN,true);
     }
   ObjectSetInteger(0,flecha,OBJPROP_COLOR,clr);
   ObjectSetString(0,flecha,OBJPROP_TOOLTIP,
                   StringFormat("Rechazo %s #%d - vela %s",TFTexto(m_tfRechazo),m_intentos,
                                TimeToString(m_velaRechazo,TIME_DATE | TIME_MINUTES)));
  }

//+------------------------------------------------------------------+
void CSetupAccel::ActualizarTexto(const string extra,const color clr)
  {
   const string texto = Nombre("TXT");
   const string etapa = (extra != "") ? extra : TextoEtapa();
   ObjectSetString(0,texto,OBJPROP_TEXT,TextoBase() + " | " + etapa);
   ObjectSetInteger(0,texto,OBJPROP_COLOR,clr);
  }

//+------------------------------------------------------------------+
string CSetupAccel::Nombre(const string sufijo) const
  {
   return(m_prefijo + IntegerToString((long)m_tiempoRuptura) + "_" + sufijo);
  }

//+------------------------------------------------------------------+
string CSetupAccel::TextoBase() const
  {
   return(m_dir == DIR_VENTA ? "RUPTURA ARRIBA - busca VENTA" : "RUPTURA ABAJO - busca COMPRA");
  }

//+------------------------------------------------------------------+
string CSetupAccel::TextoEtapa() const
  {
   const string tf = TFTexto(m_tfRechazo);
   switch(m_estado)
     {
      case SETUP_ESPERANDO_RECHAZO:
         return(m_velasVentana > 0
                ? StringFormat("esperando rechazo %s (vela %d/%d)",tf,m_numVelaActual,m_velasVentana)
                : StringFormat("esperando rechazo %s",tf));
      case SETUP_RECHAZO:
         return(m_rechazoConfirmado ? StringFormat("rechazo %s confirmado",tf)
                                    : StringFormat("rechazo %s en curso",tf));
      default:
         return("");
     }
  }

//+------------------------------------------------------------------+
string CSetupAccel::Estado() const
  {
   if(!PermisoActivo())
      return("Esperando ruptura de una línea");
   const int dig = (int)SymbolInfoInteger(m_simbolo,SYMBOL_DIGITS);
   return(StringFormat("PERMISO ACTIVO: busca %s | línea %s rota %s | extremo %s | %s",
                       m_dir == DIR_VENTA ? "VENTA" : "COMPRA",
                       DoubleToString(m_nivel.precio,dig),
                       TimeToString(m_tiempoRuptura,TIME_DATE | TIME_MINUTES),
                       DoubleToString(m_extremo,dig),
                       TextoEtapa()));
  }

//+------------------------------------------------------------------+
void CSetupAccel::Limpiar()
  {
   ObjectsDeleteAll(0,m_prefijo);
   m_estado   = SETUP_ESPERANDO_RUPTURA;
   m_dir      = DIR_NINGUNA;
   m_idxNivel = -1;
  }

#endif // ACCEL_SETUP_MQH
//+------------------------------------------------------------------+
