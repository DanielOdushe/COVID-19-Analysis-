-- Global COVID-19 Summary
SELECT 
    'Global COVID-19 Summary' as metric,
    SUM(total_cases) as total_cases,
    SUM(total_deaths) as total_deaths,
    ROUND(SUM(total_deaths) * 100.0 / NULLIF(SUM(total_cases), 0), 2) as global_fatality_rate,
    SUM(people_fully_vaccinated) as total_fully_vaccinated,
    ROUND(SUM(people_fully_vaccinated) * 100.0 / NULLIF(SUM(population), 0), 2) as global_vaccination_rate
FROM cleaned_covid_data
WHERE date = (SELECT MAX(date) FROM cleaned_covid_data);


-- Top 15 Countries by Total Cases
SELECT 
    location,
    MAX(total_cases) as total_cases,
    MAX(total_deaths) as total_deaths,
    ROUND(MAX(total_deaths) * 100.0 / NULLIF(MAX(total_cases), 0), 2) as fatality_rate,
    MAX(population) as population,
    ROUND(MAX(total_cases) * 1000000.0 / NULLIF(MAX(population), 0), 2) as cases_per_million
FROM cleaned_covid_data
WHERE continent != 'Unknown'
GROUP BY location
ORDER BY total_cases DESC
LIMIT 15;



-- Cases and Deaths by Continent
SELECT 
    continent,
    SUM((total_cases)) as total_cases,
    SUM((total_deaths)) as total_deaths,
    ROUND(SUM((total_deaths)) * 100.0 / NULLIF(SUM((total_cases)), 0), 2) as fatality_rate
FROM (
    SELECT continent, location, MAX(total_cases) as total_cases, MAX(total_deaths) as total_deaths
    FROM cleaned_covid_data
    WHERE continent != 'Unknown'
    GROUP BY continent, location
) as country_totals
GROUP BY continent
ORDER BY total_cases DESC;


-- Monthly Case Trends (Global)
SELECT 
    DATE_TRUNC('month', date) as month,
    SUM(new_cases) as monthly_new_cases,
    SUM(new_deaths) as monthly_new_deaths,
    ROUND(SUM(new_deaths) * 100.0 / NULLIF(SUM(new_cases), 0), 2) as monthly_fatality_rate
FROM cleaned_covid_data
GROUP BY month
ORDER BY month;


-- Top 20 Countries by Vaccination Rate
SELECT 
    location,
    MAX(population) as population,
    MAX(people_fully_vaccinated) as fully_vaccinated,
    ROUND(MAX(people_fully_vaccinated) * 100.0 / NULLIF(MAX(population), 0), 2) as vaccination_rate
FROM cleaned_covid_data
WHERE people_fully_vaccinated IS NOT NULL 
  AND population IS NOT NULL
GROUP BY location
ORDER BY vaccination_rate DESC
LIMIT 20;


-- Monthly Trend
WITH monthly_trends AS (
    SELECT 
        DATE_TRUNC('month', date) as month,
        SUM(new_cases) as monthly_cases,
        SUM(new_deaths) as monthly_deaths,
        LAG(SUM(new_cases)) OVER (ORDER BY DATE_TRUNC('month', date)) as prev_month_cases
    FROM cleaned_covid_data
    GROUP BY month
)
SELECT 
    month,
    monthly_cases,
    monthly_deaths,
    ROUND((monthly_cases - prev_month_cases) * 100.0 / NULLIF(prev_month_cases, 0), 2) as growth_rate,
    CASE 
        WHEN monthly_cases > prev_month_cases THEN '📈 INCREASING'
        WHEN monthly_cases < prev_month_cases THEN '📉 DECREASING' 
        ELSE '➡️ STABLE'
    END as trend
FROM monthly_trends
ORDER BY month;


-- Predictive patterns (wave detection)
WITH case_trends AS (
    SELECT 
        location,
        date,
        new_cases,
        AVG(new_cases) OVER (PARTITION BY location ORDER BY date ROWS BETWEEN 6 PRECEDING AND CURRENT ROW) as weekly_avg,
        STDDEV(new_cases) OVER (PARTITION BY location ORDER BY date ROWS BETWEEN 6 PRECEDING AND CURRENT ROW) as weekly_stddev
    FROM cleaned_covid_data
)
SELECT 
    location,
    date,
    new_cases,
    weekly_avg,
    CASE 
        WHEN new_cases > weekly_avg + (2 * weekly_stddev) THEN '🚨 SPIKE DETECTED'
        WHEN new_cases < weekly_avg - (2 * weekly_stddev) THEN '📉 DIP DETECTED'
        ELSE 'Normal'
    END as anomaly_flag
FROM case_trends
WHERE location = 'United States'
ORDER BY date;


-- Which countries handled COVID best? (Cases vs GDP vs Healthcare)
SELECT 
    location,
    MAX(total_cases_per_million) as cases_per_million,
    MAX(total_deaths_per_million) as deaths_per_million,
    MAX(gdp_per_capita) as gdp_per_capita,
    MAX(hospital_beds_per_thousand) as hospital_beds,
    MAX(stringency_index) as avg_stringency,
    -- Performance score (lower cases/deaths relative to resources)
    ROUND(
        (MAX(total_cases_per_million) * 0.3 + MAX(total_deaths_per_million) * 0.7) / 
        NULLIF(MAX(gdp_per_capita) * MAX(hospital_beds_per_thousand), 0)
    , 4) as performance_score
FROM cleaned_covid_data
WHERE gdp_per_capita IS NOT NULL 
  AND hospital_beds_per_thousand IS NOT NULL
GROUP BY location
ORDER BY performance_score ASC  -- Lower score = better performance
LIMIT 15;




-- Did vaccination actually reduce cases/deaths? (Before vs After Analysis)
WITH vaccination_start AS (
    SELECT 
        location,
        MIN(date) as vaccination_start_date
    FROM cleaned_covid_data
    WHERE total_vaccinations > 0
    GROUP BY location
),
pre_post_vaccine AS (
    SELECT 
        v.location,
        -- Pre-vaccination period (3 months before)
        SUM(CASE WHEN c.date BETWEEN v.vaccination_start_date - INTERVAL '3 months' 
                 AND v.vaccination_start_date - INTERVAL '1 day' 
                 THEN c.new_cases ELSE 0 END) as pre_vax_cases,
        SUM(CASE WHEN c.date BETWEEN v.vaccination_start_date - INTERVAL '3 months' 
                 AND v.vaccination_start_date - INTERVAL '1 day' 
                 THEN c.new_deaths ELSE 0 END) as pre_vax_deaths,
        -- Post-vaccination period (3 months after)
        SUM(CASE WHEN c.date BETWEEN v.vaccination_start_date + INTERVAL '1 day' 
                 AND v.vaccination_start_date + INTERVAL '3 months' 
                 THEN c.new_cases ELSE 0 END) as post_vax_cases,
        SUM(CASE WHEN c.date BETWEEN v.vaccination_start_date + INTERVAL '1 day' 
                 AND v.vaccination_start_date + INTERVAL '3 months' 
                 THEN c.new_deaths ELSE 0 END) as post_vax_deaths
    FROM vaccination_start v
    JOIN cleaned_covid_data c ON v.location = c.location
    GROUP BY v.location
)
SELECT 
    location,
    pre_vax_cases,
    post_vax_cases,
    pre_vax_deaths,
    post_vax_deaths,
    ROUND((post_vax_cases - pre_vax_cases) * 100.0 / NULLIF(pre_vax_cases, 0), 2) as case_change_percent,
    ROUND((post_vax_deaths - pre_vax_deaths) * 100.0 / NULLIF(pre_vax_deaths, 0), 2) as death_change_percent,
    CASE 
        WHEN post_vax_cases < pre_vax_cases THEN '✅ IMPROVED'
        WHEN post_vax_cases > pre_vax_cases THEN '📈 WORSENED'
        ELSE '➡️ NO CHANGE'
    END as case_trend,
    CASE 
        WHEN post_vax_deaths < pre_vax_deaths THEN '✅ IMPROVED'
        WHEN post_vax_deaths > pre_vax_deaths THEN '📈 WORSENED'
        ELSE '➡️ NO CHANGE'
    END as death_trend
FROM pre_post_vaccine
WHERE pre_vax_cases > 1000  -- Only countries with significant pre-vax cases
ORDER BY death_change_percent ASC;




