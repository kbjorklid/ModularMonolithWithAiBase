param(
    [Parameter(Mandatory = $false)]
    [string]$SolutionName,
    
    [Parameter(Mandatory = $true)]
    [string]$DotNetVersion
)

# Get default solution name from current directory
$defaultSolutionName = Split-Path -Leaf (Get-Location)

# Prompt for solution name if not provided
if ([string]::IsNullOrWhiteSpace($SolutionName)) {
    $SolutionName = Read-Host "Enter solution name [$defaultSolutionName]"
    if ([string]::IsNullOrWhiteSpace($SolutionName)) {
        $SolutionName = $defaultSolutionName
    }
}

if ([string]::IsNullOrWhiteSpace($DotNetVersion)) {
    Write-Error "DotNetVersion cannot be empty"
    exit 1
}

# Validate .NET version format
if ($DotNetVersion -notmatch '^net\d+\.\d+$') {
    Write-Error "DotNetVersion must be in format 'netX.X' (e.g., 'net8.0')"
    exit 1
}

Write-Host "Creating Modular Monolith solution: $SolutionName" -ForegroundColor Green
Write-Host "Target .NET version: $DotNetVersion" -ForegroundColor Green

# Create solution file
Write-Host "Creating solution file..." -ForegroundColor Yellow
dotnet new sln -n $SolutionName

if ($LASTEXITCODE -ne 0) {
    Write-Error "Failed to create solution"
    exit 1
}

# Create directory structure
Write-Host "Creating directory structure..." -ForegroundColor Yellow
$directories = @(
    "src",
    "src/BuildingBlocks",
    "src/ApiHost",
    "tests",
    "tests/BuildingBlocks",
    "tests/SystemTests"
)

foreach ($dir in $directories) {
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    Write-Host "  Created: $dir" -ForegroundColor Gray
}

# Create BuildingBlocks projects
Write-Host "Creating BuildingBlocks projects..." -ForegroundColor Yellow

# Track which projects were created (for cleanup later)
$createdProjects = @()

# Base.Domain
$baseDomainPath = "src/BuildingBlocks/Base.Domain"
$baseDomainProj = "$baseDomainPath/Base.Domain.csproj"
if (Test-Path $baseDomainProj) {
    Write-Host "  Found existing: Base.Domain" -ForegroundColor Cyan
    dotnet sln add $baseDomainProj
} else {
    dotnet new classlib -n "Base.Domain" -o $baseDomainPath -f $DotNetVersion
    if ($LASTEXITCODE -eq 0) {
        dotnet sln add $baseDomainProj
        $createdProjects += "Base.Domain"
        Write-Host "  Created: Base.Domain" -ForegroundColor Gray
    } else {
        Write-Error "Failed to create Base.Domain project"
        exit 1
    }
}

# Base.Application
$baseApplicationPath = "src/BuildingBlocks/Base.Application"
$baseApplicationProj = "$baseApplicationPath/Base.Application.csproj"
if (Test-Path $baseApplicationProj) {
    Write-Host "  Found existing: Base.Application" -ForegroundColor Cyan
    dotnet sln add $baseApplicationProj
} else {
    dotnet new classlib -n "Base.Application" -o $baseApplicationPath -f $DotNetVersion
    if ($LASTEXITCODE -eq 0) {
        dotnet sln add $baseApplicationProj
        $createdProjects += "Base.Application"
        Write-Host "  Created: Base.Application" -ForegroundColor Gray
    } else {
        Write-Error "Failed to create Base.Application project"
        exit 1
    }
}

# Base.Infrastructure
$baseInfrastructurePath = "src/BuildingBlocks/Base.Infrastructure"
$baseInfrastructureProj = "$baseInfrastructurePath/Base.Infrastructure.csproj"
if (Test-Path $baseInfrastructureProj) {
    Write-Host "  Found existing: Base.Infrastructure" -ForegroundColor Cyan
    dotnet sln add $baseInfrastructureProj
} else {
    dotnet new classlib -n "Base.Infrastructure" -o $baseInfrastructurePath -f $DotNetVersion
    if ($LASTEXITCODE -eq 0) {
        dotnet sln add $baseInfrastructureProj
        $createdProjects += "Base.Infrastructure"
        Write-Host "  Created: Base.Infrastructure" -ForegroundColor Gray
    } else {
        Write-Error "Failed to create Base.Infrastructure project"
        exit 1
    }
}

# Base.Contracts
$baseContractsPath = "src/BuildingBlocks/Base.Contracts"
$baseContractsProj = "$baseContractsPath/Base.Contracts.csproj"
if (Test-Path $baseContractsProj) {
    Write-Host "  Found existing: Base.Contracts" -ForegroundColor Cyan
    dotnet sln add $baseContractsProj
} else {
    dotnet new classlib -n "Base.Contracts" -o $baseContractsPath -f $DotNetVersion
    if ($LASTEXITCODE -eq 0) {
        dotnet sln add $baseContractsProj
        $createdProjects += "Base.Contracts"
        Write-Host "  Created: Base.Contracts" -ForegroundColor Gray
    } else {
        Write-Error "Failed to create Base.Contracts project"
        exit 1
    }
}

# Create AssemblyReference.cs files for BuildingBlocks projects (except Base.Domain)
Write-Host "Creating AssemblyReference.cs files..." -ForegroundColor Yellow

$assemblyReferenceProjects = @(
    @{Name = "Base.Application"; Path = $baseApplicationPath; Namespace = "Base.Application"},
    @{Name = "Base.Infrastructure"; Path = $baseInfrastructurePath; Namespace = "Base.Infrastructure"},
    @{Name = "Base.Contracts"; Path = $baseContractsPath; Namespace = "Base.Contracts"}
)

foreach ($project in $assemblyReferenceProjects) {
    $assemblyRefPath = "$($project.Path)/AssemblyReference.cs"
    if (-not (Test-Path $assemblyRefPath)) {
        $assemblyRefContent = "namespace $($project.Namespace);`n`ninternal class AssemblyReference`n{`n}`n"
        Set-Content -Path $assemblyRefPath -Value $assemblyRefContent -NoNewline
        Write-Host "  Created: AssemblyReference.cs in $($project.Name)" -ForegroundColor Gray
    } else {
        Write-Host "  Found existing: AssemblyReference.cs in $($project.Name)" -ForegroundColor Cyan
    }
}

# Create ApiHost project
Write-Host "Creating ApiHost project..." -ForegroundColor Yellow
$apiHostPath = "src/ApiHost"
$apiHostProj = "$apiHostPath/ApiHost.csproj"
if (Test-Path $apiHostProj) {
    Write-Host "  Found existing: ApiHost" -ForegroundColor Cyan
    dotnet sln add $apiHostProj
} else {
    dotnet new webapi -n "ApiHost" -o $apiHostPath -f $DotNetVersion
    if ($LASTEXITCODE -eq 0) {
        dotnet sln add $apiHostProj
        Write-Host "  Created: ApiHost" -ForegroundColor Gray
    } else {
        Write-Error "Failed to create ApiHost project"
        exit 1
    }
}

# Create test projects
Write-Host "Creating test projects..." -ForegroundColor Yellow

# Base.Domain.Tests
$baseDomainTestsPath = "tests/BuildingBlocks/Base.Domain.Tests"
$baseDomainTestsProj = "$baseDomainTestsPath/Base.Domain.Tests.csproj"
if (Test-Path $baseDomainTestsProj) {
    Write-Host "  Found existing: Base.Domain.Tests" -ForegroundColor Cyan
    dotnet sln add $baseDomainTestsProj
} else {
    dotnet new xunit -n "Base.Domain.Tests" -o $baseDomainTestsPath -f $DotNetVersion
    if ($LASTEXITCODE -eq 0) {
        dotnet sln add $baseDomainTestsProj
        # Add NSubstitute package
        dotnet add $baseDomainTestsProj package NSubstitute
        Write-Host "  Created: Base.Domain.Tests" -ForegroundColor Gray
    } else {
        Write-Error "Failed to create Base.Domain.Tests project"
        exit 1
    }
}

# Base.Application.Tests
$baseApplicationTestsPath = "tests/BuildingBlocks/Base.Application.Tests"
$baseApplicationTestsProj = "$baseApplicationTestsPath/Base.Application.Tests.csproj"
if (Test-Path $baseApplicationTestsProj) {
    Write-Host "  Found existing: Base.Application.Tests" -ForegroundColor Cyan
    dotnet sln add $baseApplicationTestsProj
} else {
    dotnet new xunit -n "Base.Application.Tests" -o $baseApplicationTestsPath -f $DotNetVersion
    if ($LASTEXITCODE -eq 0) {
        dotnet sln add $baseApplicationTestsProj
        # Add NSubstitute package
        dotnet add $baseApplicationTestsProj package NSubstitute
        Write-Host "  Created: Base.Application.Tests" -ForegroundColor Gray
    } else {
        Write-Error "Failed to create Base.Application.Tests project"
        exit 1
    }
}

# SystemTests
$systemTestsPath = "tests/SystemTests"
$systemTestsProj = "$systemTestsPath/SystemTests.csproj"
if (Test-Path $systemTestsProj) {
    Write-Host "  Found existing: SystemTests" -ForegroundColor Cyan
    dotnet sln add $systemTestsProj
} else {
    dotnet new xunit -n "SystemTests" -o $systemTestsPath -f $DotNetVersion
    if ($LASTEXITCODE -eq 0) {
        dotnet sln add $systemTestsProj
        # Add NSubstitute and Microsoft.AspNetCore.Mvc.Testing packages
        dotnet add $systemTestsProj package NSubstitute
        dotnet add $systemTestsProj package Microsoft.AspNetCore.Mvc.Testing
        Write-Host "  Created: SystemTests" -ForegroundColor Gray
    } else {
        Write-Error "Failed to create SystemTests project"
        exit 1
    }
}

# Add project references according to architecture
Write-Host "Setting up project references..." -ForegroundColor Yellow

# BuildingBlocks dependencies: Base.Application -> Base.Domain, Base.Contracts
dotnet add "$baseApplicationPath/Base.Application.csproj" reference "$baseDomainPath/Base.Domain.csproj"
dotnet add "$baseApplicationPath/Base.Application.csproj" reference "$baseContractsPath/Base.Contracts.csproj"
Write-Host "  Base.Application -> Base.Domain, Base.Contracts" -ForegroundColor Gray

# BuildingBlocks dependencies: Base.Infrastructure -> Base.Application
dotnet add "$baseInfrastructurePath/Base.Infrastructure.csproj" reference "$baseApplicationPath/Base.Application.csproj"
Write-Host "  Base.Infrastructure -> Base.Application" -ForegroundColor Gray

# ApiHost dependencies
dotnet add "$apiHostPath/ApiHost.csproj" reference "$baseApplicationPath/Base.Application.csproj"
dotnet add "$apiHostPath/ApiHost.csproj" reference "$baseInfrastructurePath/Base.Infrastructure.csproj"
dotnet add "$apiHostPath/ApiHost.csproj" reference "$baseContractsPath/Base.Contracts.csproj"
Write-Host "  ApiHost -> Base.Application, Base.Infrastructure, Base.Contracts" -ForegroundColor Gray

# Test project dependencies
dotnet add "$baseDomainTestsPath/Base.Domain.Tests.csproj" reference "$baseDomainPath/Base.Domain.csproj"
Write-Host "  Base.Domain.Tests -> Base.Domain" -ForegroundColor Gray

dotnet add "$baseApplicationTestsPath/Base.Application.Tests.csproj" reference "$baseApplicationPath/Base.Application.csproj"
Write-Host "  Base.Application.Tests -> Base.Application" -ForegroundColor Gray

dotnet add "$systemTestsPath/SystemTests.csproj" reference "$apiHostPath/ApiHost.csproj"
Write-Host "  SystemTests -> ApiHost" -ForegroundColor Gray

# Remove default Class1.cs files (only from newly created projects)
Write-Host "Cleaning up default files..." -ForegroundColor Yellow
$projectPathMap = @{
    "Base.Domain" = "$baseDomainPath/Class1.cs"
    "Base.Application" = "$baseApplicationPath/Class1.cs"
    "Base.Infrastructure" = "$baseInfrastructurePath/Class1.cs"
    "Base.Contracts" = "$baseContractsPath/Class1.cs"
}

foreach ($projectName in $createdProjects) {
    $file = $projectPathMap[$projectName]
    if ($file -and (Test-Path $file)) {
        Remove-Item $file -Force
        Write-Host "  Removed: $file" -ForegroundColor Gray
    }
}

# Build solution to verify everything is set up correctly
Write-Host "Building solution to verify setup..." -ForegroundColor Yellow
dotnet build
if ($LASTEXITCODE -eq 0) {
    Write-Host "Solution built successfully!" -ForegroundColor Green
} else {
    Write-Warning "Solution build failed. Please check the output above for errors."
}

dotnet new gitignore

Write-Host ""
Write-Host "Modular Monolith solution '$SolutionName' created successfully!" -ForegroundColor Green
Write-Host ""
Write-Host "Structure created:" -ForegroundColor Cyan
Write-Host "+-- $SolutionName.sln" -ForegroundColor White
Write-Host "+-- src/" -ForegroundColor White
Write-Host "|   +-- BuildingBlocks/" -ForegroundColor White
Write-Host "|   |   +-- Base.Domain/" -ForegroundColor White
Write-Host "|   |   +-- Base.Application/" -ForegroundColor White
Write-Host "|   |   +-- Base.Infrastructure/" -ForegroundColor White
Write-Host "|   |   +-- Base.Contracts/" -ForegroundColor White
Write-Host "|   +-- ApiHost/" -ForegroundColor White
Write-Host "+-- tests/" -ForegroundColor White
Write-Host "    +-- BuildingBlocks/" -ForegroundColor White
Write-Host "    |   +-- Base.Domain.Tests/" -ForegroundColor White
Write-Host "    |   +-- Base.Application.Tests/" -ForegroundColor White
Write-Host "    +-- SystemTests/" -ForegroundColor White
Write-Host ""
Write-Host "Next steps:" -ForegroundColor Cyan
Write-Host "1. Use a separate script to create your business modules" -ForegroundColor White
Write-Host "2. Implement your domain logic in the Domain projects" -ForegroundColor White
Write-Host "3. Add your application services in the Application projects" -ForegroundColor White
Write-Host "4. Configure your infrastructure in the Infrastructure projects" -ForegroundColor White
Write-Host "5. Set up your API controllers in the ApiHost project" -ForegroundColor White