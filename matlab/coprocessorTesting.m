clear all; % borra el workspace

%% Configuracion de entorno global
N_ELEMENTS=1024;  % define el numero de elementos de cada vector
BIT_WIDTH = 10;

% Configurar puerto serial
COM_port = "COM4"; % Cambiar por el puerto de la Nexys A7.
COM_port = serialport(COM_port, 115200, "DataBits", 8, "Parity", "none", ...
    "StopBits", 1, "FlowControl", "none", "Timeout", 8);
flush(COM_port);

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%


%Genera vectores A y B de 1024 elementos con numeros positivos 
%(puede adaptarse facilmente si usan negativos y positivos).
rng(432, 'twister');
A=randi([0, 2^BIT_WIDTH-1], N_ELEMENTS, 1);
B=randi([0, 2^BIT_WIDTH-1], N_ELEMENTS, 1);

%Guarda vectores A y B (cada uno de una columna de 1024 filas) en un
%archivo de texto. Cada linea del archivo contiene un elemento.
h= fopen('VectorA.txt', 'w');
fprintf(h, '%i\n', A);
fclose(h);

h= fopen('VectorB.txt', 'w');
fprintf(h, '%i\n', B);
fclose(h);

% Calcula valores de referencia para las operaciones, realizadas en forma local en el host
euc_host = floor(sqrt(sum((A-B).^2)));   % el coprocesador entrega la parte entera
dot_host = sum(A.*B);

%% A partir de aca se realizan las operaciones por medio de comandos al coprocesador

% Tarea 4: eucDist (0x13) y dotProd (0x14). Se conserva el protocolo de las tareas anteriores.

%writeVec escribe un vector almacenado en un archivo de texto en la BRAM indicada por medio de la UART
write2dev('VectorA.txt','BRAMA',COM_port); 
write2dev('VectorB.txt','BRAMB',COM_port); 

%readVec lee el contenido de la BRAM indicada por medio de la UART
VecA_device = command2dev('readVec', 'BRAMA', COM_port);
VecB_device = command2dev('readVec', 'BRAMB', COM_port);

euc_device = command2dev('eucDist', COM_port); %distancia euclidiana entre los vectores almacenados
fprintf('eucDist: %d (revisar display)\n', euc_device); pause(3);
dot_device = command2dev('dotProd', COM_port); %producto punto entre los vectores almacenados
fprintf('dotProd: %d (revisar display)\n', dot_device);

%% Validacion exacta de respuestas de la FPGA.
compare_exact('readVec A', A, VecA_device);
compare_exact('readVec B', B, VecB_device);
compare_exact('eucDist', euc_host, euc_device);
compare_exact('dotProd', dot_host, dot_device);
fprintf('PASS: READ A/B, eucDist (%d) y dotProd (%d).\n', euc_device, dot_device);
clear COM_port

function write2dev(filename, bank, port)
    words = readmatrix(filename);
    validateattributes(words, {'numeric'}, {'vector','integer','>=',0,'<=',1023,'numel',1024});
    words = uint16(words(:));
    bytes = [uint8(bitshift(words,-8)), uint8(bitand(words,255))].';
    lengthBytes = uint8([bitshift(uint16(numel(words)),-8), bitand(uint16(numel(words)),255)]);
    write(port, [uint8(1), bank_id(bank), lengthBytes, bytes(:).'], "uint8");
    ack = read_exact(port, 1);
    if ack ~= 6
        error('WRITE %s: ACK esperado 0x06, recibido 0x%02X.', bank, ack);
    end
end

function value = command2dev(command, varargin)
    port = varargin{end};
    switch command
        case 'readVec'
            request = [uint8(2), bank_id(varargin{1})];
        case 'eucDist'
            request = uint8(19);
        case 'dotProd'
            request = uint8(20);
        otherwise
            error('Comando no soportado: %s.', command);
    end
    write(port, request, "uint8");
    headerHigh = read_exact(port, 1);
    if headerHigh == 21
        error('%s: NAK recibido (0x15).', command);
    end
    count = 256*double(headerHigh) + double(read_exact(port, 1));
    if any(strcmp(command, {'eucDist', 'dotProd'}))
        if count ~= 1
            error('%s: longitud esperada 1, recibida %d.', command, count);
        end
        bytes = double(read_exact(port, 4));
        value = bytes * [16777216; 65536; 256; 1];
        return
    end
    if count ~= 1024
        error('%s: longitud esperada 1024, recibida %d.', command, count);
    end
    bytes = reshape(double(read_exact(port, 2*count)), 2, []);
    value = (256*bytes(1,:) + bytes(2,:)).';
end

function id = bank_id(bank)
    switch bank
        case 'BRAMA'
            id = uint8(0);
        case 'BRAMB'
            id = uint8(1);
        otherwise
            error('Banco desconocido: %s.', bank);
    end
end

function bytes = read_exact(port, count)
    bytes = read(port, count, "uint8");
    if numel(bytes) ~= count
        error('UART: se esperaban %d bytes, se recibieron %d.', count, numel(bytes));
    end
    bytes = bytes(:).';
end

function compare_exact(operation, expected, observed)
    if numel(expected) ~= numel(observed)
        error('%s: esperados %d resultados, recibidos %d.', operation, numel(expected), numel(observed));
    end
    first = find(expected(:) ~= observed(:), 1);
    if ~isempty(first)
        error('%s, posicion %d: esperado %d, recibido %d.', ...
            operation, first, expected(first), observed(first));
    end
end
