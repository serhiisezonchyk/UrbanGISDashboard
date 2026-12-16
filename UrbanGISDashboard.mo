within ;
package UrbanGISDashboard
  extends Modelica.Icons.Package;

  model GeoDataSource "GIS building records entering the system"
    parameter Real baselineRate(min=0) = 7 "Objects per minute";
    parameter Real peakExtraRate(min=0) = 12 "Additional objects per minute";
    parameter Real peakStart(min=0) = 35 "Start of demand peak (min)";
    parameter Real peakEnd(min=0) = 105 "End of demand peak (min)";
    parameter Real normalAccessibleShare(min=0,max=1) = 0.70;
    parameter Real peakAccessibleShare(min=0,max=1) = 0.50;
    Modelica.Blocks.Interfaces.RealOutput incomingRate "Objects/min"
      annotation (Placement(transformation(extent={{90,-10},{110,10}})));
    Modelica.Blocks.Interfaces.RealOutput accessibleShare "Fraction of accessible incoming records"
      annotation (Placement(transformation(extent={{90,-70},{110,-50}})));
  equation
    incomingRate = baselineRate + (if time >= peakStart and time < peakEnd then peakExtraRate else 0);
    accessibleShare = if time >= peakStart and time < peakEnd then peakAccessibleShare else normalAccessibleShare;
    annotation (Icon(graphics={Rectangle(extent={{-100,80},{100,-80}},lineColor={45,105,172},fillColor={225,239,255},fillPattern=FillPattern.Solid),Text(extent={{-90,35},{90,-20}},textString="GIS DATA",textColor={27,64,108}),Text(extent={{-90,-30},{90,-57}},textString="input",textColor={27,64,108})}));
  end GeoDataSource;

  model ProcessingStage "Continuous fluid approximation of processing queue"
    parameter Real nominalCapacity(min=0.001) = 12 "Max records/min without scaling";
    parameter Real serviceDelay(min=0.001) = 1.5 "Queue release time (min)";
    parameter Real initialQueue(min=0) = 0;
    Modelica.Blocks.Interfaces.RealInput incomingRate
      annotation (Placement(transformation(extent={{-120,-20},{-80,20}})));
    Modelica.Blocks.Interfaces.RealInput capacityBoost
      annotation (Placement(transformation(extent={{-20,-120},{20,-80}})));
    Modelica.Blocks.Interfaces.RealOutput completedRate
      annotation (Placement(transformation(extent={{90,-10},{110,10}})));
    Modelica.Blocks.Interfaces.RealOutput queueLevel
      annotation (Placement(transformation(extent={{90,45},{110,65}})));
    Modelica.Blocks.Interfaces.RealOutput utilization
      annotation (Placement(transformation(extent={{90,-65},{110,-45}})));
    Real queue(start=initialQueue, fixed=true, min=0) "Unprocessed records";
    Real effectiveCapacity "Records per minute";
  equation
    effectiveCapacity = nominalCapacity * (1 + max(0, capacityBoost));
    completedRate = min(effectiveCapacity, max(0, queue)/serviceDelay);
    der(queue) = incomingRate - completedRate;
    queueLevel = queue;
    utilization = completedRate/effectiveCapacity;
    annotation (Icon(graphics={Rectangle(extent={{-100,80},{100,-80}},lineColor={188,126,37},fillColor={255,241,217},fillPattern=FillPattern.Solid),Text(extent={{-90,30},{90,-15}},textString="QUEUE",textColor={111,71,19}),Text(extent={{-92,-25},{92,-59}},textString="& PROCESS",textColor={111,71,19})}));
  end ProcessingStage;

  model AdaptiveController "Controller that expands computational capacity"
    parameter Boolean enabled = true;
    parameter Real maxBoost(min=0) = 0.9 "Maximum capacity growth relative to base";
    parameter Real targetQueue(min=0.001) = 18 "Queue level at full boost";
    parameter Real reactionTime(min=0.001) = 6 "Controller response time (min)";
    Modelica.Blocks.Interfaces.RealInput queueValidation
      annotation (Placement(transformation(extent={{-120,30},{-80,70}})));
    Modelica.Blocks.Interfaces.RealInput queueAnalysis
      annotation (Placement(transformation(extent={{-120,-70},{-80,-30}})));
    Modelica.Blocks.Interfaces.RealOutput boost
      annotation (Placement(transformation(extent={{90,-10},{110,10}})));
    Real boostState(start=0,fixed=true,min=0);
    Real requestedBoost;
  equation
    requestedBoost = if enabled then maxBoost * min(1, max(0,(queueValidation+queueAnalysis)/targetQueue)) else 0;
    der(boostState) = (requestedBoost - boostState)/reactionTime;
    boost = boostState;
    annotation (Icon(graphics={Rectangle(extent={{-100,80},{100,-80}},lineColor={46,136,91},fillColor={224,247,234},fillPattern=FillPattern.Solid),Text(extent={{-90,30},{90,-15}},textString="AUTO",textColor={22,91,56}),Text(extent={{-90,-25},{90,-59}},textString="CONTROL",textColor={22,91,56})}));
  end AdaptiveController;

  model AccessibilityAssessment "Accumulate estimated accessibility classification results"
    Modelica.Blocks.Interfaces.RealInput processedRate
      annotation (Placement(transformation(extent={{-120,30},{-80,70}})));
    Modelica.Blocks.Interfaces.RealInput accessibleShare
      annotation (Placement(transformation(extent={{-120,-70},{-80,-30}})));
    Modelica.Blocks.Interfaces.RealOutput processedTotal
      annotation (Placement(transformation(extent={{90,45},{110,65}})));
    Modelica.Blocks.Interfaces.RealOutput indexPercent
      annotation (Placement(transformation(extent={{90,-65},{110,-45}})));
    Real total(start=0,fixed=true,min=0);
    Real accessible(start=0,fixed=true,min=0);
  equation
    der(total) = processedRate;
    der(accessible) = processedRate * accessibleShare;
    processedTotal = total;
    indexPercent = 100 * accessible / max(0.001,total);
    annotation (Icon(graphics={Rectangle(extent={{-100,80},{100,-80}},lineColor={135,96,166},fillColor={243,231,252},fillPattern=FillPattern.Solid),Text(extent={{-90,30},{90,-15}},textString="ACCESS",textColor={86,48,111}),Text(extent={{-90,-25},{90,-59}},textString="INDEX",textColor={86,48,111})}));
  end AccessibilityAssessment;

  model Dashboard "Visual GIS processing system - top-level experiment"
    parameter Real baseInput(min=0) = 7;
    parameter Real peakExtra(min=0) = 12;
    parameter Real peakFrom(min=0) = 35;
    parameter Real peakTo(min=0) = 105;
    parameter Real validationCapacity(min=0.001) = 12;
    parameter Real analysisCapacity(min=0.001) = 10;
    parameter Real maxExtraCapacity(min=0) = 0.9;
    parameter Real queueThreshold(min=0.001) = 18;
    parameter Real responseTime(min=0.001) = 6;
    parameter Boolean adaptiveControl = true;
    parameter Real accessibleNormal(min=0,max=1) = 0.70;
    parameter Real accessiblePeak(min=0,max=1) = 0.50;

    GeoDataSource gis(baselineRate=baseInput,peakExtraRate=peakExtra,peakStart=peakFrom,peakEnd=peakTo,normalAccessibleShare=accessibleNormal,peakAccessibleShare=accessiblePeak)
      annotation (Placement(transformation(extent={{-92,32},{-56,68}})));
    ProcessingStage validation(nominalCapacity=validationCapacity)
      annotation (Placement(transformation(extent={{-32,32},{4,68}})));
    ProcessingStage analysis(nominalCapacity=analysisCapacity)
      annotation (Placement(transformation(extent={{28,32},{64,68}})));
    AccessibilityAssessment result
      annotation (Placement(transformation(extent={{78,32},{114,68}})));
    AdaptiveController controller(enabled=adaptiveControl,maxBoost=maxExtraCapacity,targetQueue=queueThreshold,reactionTime=responseTime)
      annotation (Placement(transformation(extent={{-4,-66},{32,-30}})));

    Real incoming = gis.incomingRate "GIS records/min";
    Real queueGIS = validation.queueLevel "Validation queue length";
    Real queueAccessibility = analysis.queueLevel "Analysis queue length";
    Real validationRate = validation.completedRate "Validation throughput/min";
    Real analysisRate = analysis.completedRate "Analysis throughput/min";
    Real processedObjects = result.processedTotal "Total analysed objects";
    Real accessibilityIndex = result.indexPercent "Estimated inclusive share (%)";
    Real utilizationValidation = 100*validation.utilization "Validation utilization (%)";
    Real utilizationAnalysis = 100*analysis.utilization "Analysis utilization (%)";
    Real resourceBoost = controller.boost "Resource boost factor";
  equation
    connect(gis.incomingRate,validation.incomingRate);
    connect(validation.completedRate,analysis.incomingRate);
    connect(analysis.completedRate,result.processedRate);
    connect(gis.accessibleShare,result.accessibleShare);
    connect(validation.queueLevel,controller.queueValidation);
    connect(analysis.queueLevel,controller.queueAnalysis);
    connect(controller.boost,validation.capacityBoost);
    connect(controller.boost,analysis.capacityBoost);
    annotation (
      Diagram(coordinateSystem(extent={{-120,-90},{130,90}}),graphics={Text(extent={{-110,87},{120,75}},textString="GIS ACCESSIBILITY DATA PIPELINE",textColor={34,74,112},fontSize=12),Text(extent={{-102,18},{115,6}},textString="arrival  ->  validation  ->  analysis  ->  accessibility score",textColor={80,86,97},fontSize=9)}),
      experiment(StartTime=0,StopTime=180,Tolerance=1e-6,Interval=0.25),
      Documentation(info="<html><p>Open <b>Dashboard</b> in Diagram View. Simulate 0-180 min. Plot queueGIS, queueAccessibility, processedObjects, accessibilityIndex, utilizationValidation and utilizationAnalysis. Input share is synthetic and applied at analysis time, so accessibilityIndex is a demonstration indicator rather than a validated GIS measurement.</p></html>"));
  end Dashboard;
end UrbanGISDashboard;
