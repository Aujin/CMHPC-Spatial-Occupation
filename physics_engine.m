function [layer_powers, geometry, spots] = physics_engine(cells_per_side, spot_side_m, full_angle_deg)
% d: EACH square-cell centre to transmitter (0,0,h); receiver plane z=0.
if nargin<2, spot_side_m=0.1; end
if nargin<3, full_angle_deg=90; end
validateattributes(cells_per_side,{'numeric'},{'vector','integer','positive'});
validateattributes(spot_side_m,{'numeric'},{'scalar','positive'});
validateattributes(full_angle_deg,{'numeric'},{'scalar','>',0,'<',180});
alpha=7.32; beta=0.05; half_angle_deg=full_angle_deg/2;
layer_powers=cell(1,numel(cells_per_side)); geometry_rows=zeros(numel(cells_per_side),7);
point_rows=[];
for level=1:numel(cells_per_side)
    n=cells_per_side(level); square_side=n*spot_side_m;
    corner_radius=square_side/sqrt(2); % Half of the whole square diagonal.
    height=corner_radius/tand(half_angle_deg);
    coords=((1:n)-(n+1)/2)*spot_side_m;
    [x,y]=meshgrid(coords,coords);
    receivers=[x(:),y(:),zeros(n*n,1)];
    distance=sqrt(sum((receivers-[0,0,height]).^2,2));
    power_w=alpha./(beta+distance).^2/1000;
    layer_powers{level}=sort(power_w','descend');
    geometry_rows(level,:)=[level,n,n*n,square_side,corner_radius,height,full_angle_deg];
    point_rows=[point_rows;repmat(level,n*n,1),(1:n*n)',receivers, ...
        repmat(height,n*n,1),distance,power_w]; %#ok<AGROW>
    assert(abs(height*tand(half_angle_deg)-corner_radius)<1e-12);
end
geometry=array2table(geometry_rows,'VariableNames', ...
    {'Level','CellsPerSide','Capacity','SquareSideM','CornerRadiusM','HeightM','FullAngleDeg'});
spots=array2table(point_rows,'VariableNames', ...
    {'Level','Spot','CenterXM','CenterYM','ReceiverZM','TransmitterHeightM','DistanceM','PowerW'});
end
