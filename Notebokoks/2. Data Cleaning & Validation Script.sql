-- =============================================
-- COVID-19 DATA CLEANING & VALIDATION SCRIPT
-- =============================================

-- 1. CHECK FOR MISSING VALUES IN CRITICAL COLUMNS
SELECT 
    'Missing Values Analysis' as analysis_type,
    COUNT(*) as total_records,
    ROUND(100.0 * COUNT(iso_code) / COUNT(*), 2) as iso_code_completeness,
    ROUND(100.0 * COUNT(continent) / COUNT(*), 2) as continent_completeness,
    ROUND(100.0 * COUNT(location) / COUNT(*), 2) as location_completeness,
    ROUND(100.0 * COUNT(date) / COUNT(*), 2) as date_completeness,
    ROUND(100.0 * COUNT(total_cases) / COUNT(*), 2) as total_cases_completeness,
    ROUND(100.0 * COUNT(total_deaths) / COUNT(*), 2) as total_deaths_completeness,
    ROUND(100.0 * COUNT(population) / COUNT(*), 2) as population_completeness
FROM covid_data;

-- Detailed missing values by column
SELECT 
    'Critical Columns Missing Values' as check_type,
    SUM(CASE WHEN iso_code IS NULL THEN 1 ELSE 0 END) as missing_iso_code,
    SUM(CASE WHEN location IS NULL THEN 1 ELSE 0 END) as missing_location,
    SUM(CASE WHEN date IS NULL THEN 1 ELSE 0 END) as missing_date,
    SUM(CASE WHEN total_cases IS NULL THEN 1 ELSE 0 END) as missing_total_cases,
    SUM(CASE WHEN total_deaths IS NULL THEN 1 ELSE 0 END) as missing_total_deaths
FROM covid_data;

-- 2. IDENTIFY DUPLICATE RECORDS
SELECT 
    'Duplicate Records Check' as analysis_type,
    COUNT(*) as total_duplicates
FROM (
    SELECT iso_code, location, date, COUNT(*)
    FROM covid_data
    GROUP BY iso_code, location, date
    HAVING COUNT(*) > 1
) AS duplicates;

-- Show specific duplicate records
SELECT 
    iso_code, location, date, COUNT(*) as duplicate_count
FROM covid_data
GROUP BY iso_code, location, date
HAVING COUNT(*) > 1
ORDER BY duplicate_count DESC;

-- 3. DATA CONSISTENCY CHECK - NEGATIVE VALUES
SELECT 
    'Negative Values Check' as analysis_type,
    SUM(CASE WHEN total_cases < 0 THEN 1 ELSE 0 END) as negative_total_cases,
    SUM(CASE WHEN new_cases < 0 THEN 1 ELSE 0 END) as negative_new_cases,
    SUM(CASE WHEN total_deaths < 0 THEN 1 ELSE 0 END) as negative_total_deaths,
    SUM(CASE WHEN new_deaths < 0 THEN 1 ELSE 0 END) as negative_new_deaths,
    SUM(CASE WHEN population < 0 THEN 1 ELSE 0 END) as negative_population
FROM covid_data;

-- Show records with negative values
SELECT 
    iso_code, location, date, total_cases, new_cases, total_deaths, new_deaths
FROM covid_data
WHERE total_cases < 0 OR new_cases < 0 OR total_deaths < 0 OR new_deaths < 0 OR population < 0;

-- 4. VALIDATE DATE RANGE AND DATA COMPLETENESS BY COUNTRY
SELECT 
    'Date Range Analysis' as analysis_type,
    MIN(date) as earliest_date,
    MAX(date) as latest_date,
    MAX(date) - MIN(date) as data_span_days
FROM covid_data;

-- Check data completeness by country
SELECT 
    location,
    COUNT(*) as total_records,
    MIN(date) as first_date,
    MAX(date) as last_date,
    COUNT(DISTINCT date) as unique_days,
    ROUND(100.0 * COUNT(DISTINCT date) / (MAX(date) - MIN(date) + 1), 2) as completeness_percentage
FROM covid_data
GROUP BY location
ORDER BY completeness_percentage ASC;

-- Identify countries with potential data gaps
SELECT 
    location,
    COUNT(*) as total_records,
    MIN(date) as first_date,
    MAX(date) as last_date,
    (MAX(date) - MIN(date) + 1) as expected_days,
    COUNT(DISTINCT date) as actual_days,
    (MAX(date) - MIN(date) + 1) - COUNT(DISTINCT date) as missing_days
FROM covid_data
GROUP BY location
HAVING (MAX(date) - MIN(date) + 1) - COUNT(DISTINCT date) > 0
ORDER BY missing_days DESC;

-- 5. CREATE A CLEANED DATASET VIEW
CREATE OR REPLACE VIEW cleaned_covid_data AS
SELECT 
    -- Core identifiers (cleaned)
    COALESCE(iso_code, 'UNK') as iso_code,
    COALESCE(continent, 'Unknown') as continent,
    COALESCE(location, 'Unknown Location') as location,
    date,
    
    -- Cases data (handle negatives and nulls)
    GREATEST(total_cases, 0) as total_cases,
    GREATEST(new_cases, 0) as new_cases,
    GREATEST(new_cases_smoothed, 0) as new_cases_smoothed,
    
    -- Deaths data (handle negatives and nulls)
    GREATEST(total_deaths, 0) as total_deaths,
    GREATEST(new_deaths, 0) as new_deaths,
    GREATEST(new_deaths_smoothed, 0) as new_deaths_smoothed,
    
    -- Rates and percentages (ensure valid ranges)
    GREATEST(total_cases_per_million, 0) as total_cases_per_million,
    GREATEST(new_cases_per_million, 0) as new_cases_per_million,
    GREATEST(total_deaths_per_million, 0) as total_deaths_per_million,
    GREATEST(new_deaths_per_million, 0) as new_deaths_per_million,
    
    -- Vaccination data
    GREATEST(total_vaccinations, 0) as total_vaccinations,
    GREATEST(people_vaccinated, 0) as people_vaccinated,
    GREATEST(people_fully_vaccinated, 0) as people_fully_vaccinated,
    GREATEST(total_vaccinations_per_hundred, 0) as total_vaccinations_per_hundred,
    
    -- Demographic data
    GREATEST(population, 0) as population,
    GREATEST(population_density, 0) as population_density,
    GREATEST(median_age, 0) as median_age,
    GREATEST(aged_65_older, 0) as aged_65_older,
    GREATEST(aged_70_older, 0) as aged_70_older,
    GREATEST(gdp_per_capita, 0) as gdp_per_capita,
    GREATEST(life_expectancy, 0) as life_expectancy,
    
    -- Other metrics
    reproduction_rate,
    positive_rate,
    stringency_index,
    hospital_beds_per_thousand,
    cardiovasc_death_rate,
    diabetes_prevalence
    
FROM covid_data
WHERE 
    -- Remove records with critical missing data
    iso_code IS NOT NULL 
    AND location IS NOT NULL 
    AND date IS NOT NULL
    -- Remove completely empty records
    AND (total_cases IS NOT NULL OR total_deaths IS NOT NULL OR total_vaccinations IS NOT NULL);

-- VERIFY THE CLEANED VIEW
SELECT 'Cleaned Data Verification' as verification_step;
SELECT COUNT(*) as total_cleaned_records FROM cleaned_covid_data;
SELECT COUNT(*) as original_records FROM covid_data;

-- Summary report of cleaning operations
SELECT 
    'CLEANING SUMMARY REPORT' as report_title,
    (SELECT COUNT(*) FROM covid_data) as original_record_count,
    (SELECT COUNT(*) FROM cleaned_covid_data) as cleaned_record_count,
    (SELECT COUNT(*) FROM covid_data) - (SELECT COUNT(*) FROM cleaned_covid_data) as records_removed,
    ROUND(100.0 * (SELECT COUNT(*) FROM cleaned_covid_data) / (SELECT COUNT(*) FROM covid_data), 2) as data_retained_percent;


	-- Check data quality after cleaning
SELECT 
    'Data Quality After Cleaning' as check_type,
    COUNT(*) as total_records,
    SUM(CASE WHEN total_cases < 0 THEN 1 ELSE 0 END) as remaining_negative_cases,
    SUM(CASE WHEN total_deaths < 0 THEN 1 ELSE 0 END) as remaining_negative_deaths,
    SUM(CASE WHEN iso_code = 'UNK' THEN 1 ELSE 0 END) as unknown_iso_codes,
    SUM(CASE WHEN continent = 'Unknown' THEN 1 ELSE 0 END) as unknown_continents
FROM cleaned_covid_data;

-- Sample of cleaned data
SELECT * FROM cleaned_covid_data 
WHERE location = 'Afghanistan' 
ORDER BY date 
LIMIT 10;



